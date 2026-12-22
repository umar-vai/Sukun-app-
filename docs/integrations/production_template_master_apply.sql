-- REAL APPLY. Run once in the Production SQL editor after the dry run report was reviewed and a backup exists.
-- Any error aborts the whole transaction and nothing is kept.
begin;
set local lock_timeout = '3s';
set local statement_timeout = '120s';

do $$
begin
  if to_regclass('public.care_templates') is null
     or to_regclass('public.integration_inbox') is null
     or to_regclass('public.content_items') is null
     or to_regprocedure('private.require_integration_actor(uuid)') is null
     or to_regprocedure('public.integration_apply_prescription_event(uuid,jsonb)') is null then
    raise exception 'PRE-FLIGHT FAILED: the CRM integration core (20261120*) is missing.';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'care_templates'
                   and column_name = 'notification_title') then
    raise exception 'PRE-FLIGHT FAILED: care_templates.notification_title is missing.';
  end if;
  if to_regclass('private.integration_flags') is not null then
    raise exception 'PRE-FLIGHT FAILED: integration_flags already exists (already applied?).';
  end if;
  if exists (select 1 from public.care_templates where id !~ '^[a-z][0-9]{2}$') then
    raise exception 'PRE-FLIGHT FAILED: unexpected template ids.';
  end if;
end $$;

create temp table template_master_before on commit drop as
select id, private_rev from (
  select t.id, encode(sha256(convert_to(jsonb_build_array(
    t.id, t.category, t.action_type, t.title, t.instruction,
    t.notification_title, t.default_times::text[], t.resource_refs,
    t.requires_resource, t.sort_order, t.is_active)::text, 'UTF8')), 'hex') as private_rev
  from public.care_templates t
) x;

-- ==== 20261215090000_crm_template_master
-- CRM becomes the master of the care (amal) templates (owner decision 2026-12-14).
--
-- After the one-time seed (the 51 templates the app already has), raqis edit
-- templates in the CRM and the CRM pushes every save to the app with
-- PUT /templates/{template_id}. The change is live at once, so a new
-- prescription never bounces on a template the app does not know.
--
-- What this migration adds:
--   1. private.integration_flags with templates_master = 'app' | 'crm'.
--      It starts as 'app' everywhere. The switch to 'crm' is the cutover and
--      is a deliberate, separate step (owner approval on Production).
--   2. care_templates.crm_revision and managed_by. Ids may now also be
--      crm-<id> for templates first created in the CRM.
--   3. public.integration_upsert_template: validated, ordered, audited
--      create/update from the CRM. Refused unless the flag is 'crm'.
--   4. public.integration_export_resources: what a template may link to
--      (titles only, never body text, never staff_only).
--   5. While the flag is 'crm', a signed-in user (the in-app editor) can no
--      longer write care_templates; the app shows the editor read-only.
--      Server-side writes without an end-user JWT (this integration,
--      migrations) are not affected.
--   6. integration_apply_prescription_event: a template_revision that differs
--      from the current one becomes a rejection while the flag is 'crm'
--      (it stays a warning while the app is master).
--
-- Nothing here rewrites an existing plan: plans copy template text when they
-- are created, so clinical history stays intact.
--
-- ROLLBACK (keeps data):
--   update private.integration_flags set value = 'app' where key = 'templates_master';
--   That alone restores the in-app editor and the old prescription behaviour.

-- ---------------------------------------------------------------------------
-- 1. Flag
-- ---------------------------------------------------------------------------
create table if not exists private.integration_flags (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now(),
  constraint integration_flags_templates_master
    check (key <> 'templates_master' or value in ('app', 'crm'))
);

revoke all on table private.integration_flags from public, anon, authenticated;

insert into private.integration_flags (key, value)
values ('templates_master', 'app')
on conflict (key) do nothing;

create or replace function private.templates_master()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select f.value from private.integration_flags f where f.key = 'templates_master'),
    'app'
  );
$$;

revoke execute on function private.templates_master() from public, anon, authenticated;

-- For the app: true when the template editor must be read-only.
create or replace function public.care_templates_managed_by_crm()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.templates_master() = 'crm';
$$;

revoke all on function public.care_templates_managed_by_crm() from public, anon;
grant execute on function public.care_templates_managed_by_crm() to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. Columns and id format
-- ---------------------------------------------------------------------------
alter table public.care_templates
  add column if not exists crm_revision integer,
  add column if not exists managed_by text not null default 'app';

alter table public.care_templates drop constraint if exists care_templates_managed_by;
alter table public.care_templates add constraint care_templates_managed_by
  check (managed_by in ('app', 'crm'));

alter table public.care_templates drop constraint if exists care_templates_crm_revision;
alter table public.care_templates add constraint care_templates_crm_revision
  check (crm_revision is null or crm_revision >= 1);

alter table public.care_templates drop constraint if exists care_templates_id_format;
alter table public.care_templates add constraint care_templates_id_format
  check (id ~ '^([a-z][0-9]{2}|crm-[a-z0-9][a-z0-9_-]{0,59})$');

comment on column public.care_templates.crm_revision is
  'Per template counter from the CRM. A push with a lower or equal value is stale.';
comment on column public.care_templates.managed_by is
  'app = last written in the app; crm = last written by the CRM integration.';

-- ---------------------------------------------------------------------------
-- 3. Lock the in-app editor while the CRM is master
-- ---------------------------------------------------------------------------
create or replace function private.guard_care_template_master()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- auth.uid() is set only for requests from a signed-in app user. The CRM
  -- integration runs with the service role, and migrations have no JWT.
  if (select auth.uid()) is not null and private.templates_master() = 'crm' then
    raise exception 'Templates are managed in the CRM.'
      using errcode = '42501', hint = 'templates_managed_by_crm';
  end if;
  return coalesce(new, old);
end;
$$;

revoke execute on function private.guard_care_template_master() from public, anon, authenticated;

drop trigger if exists care_templates_master_guard on public.care_templates;
create trigger care_templates_master_guard
before insert or update or delete on public.care_templates
for each row execute function private.guard_care_template_master();

-- ---------------------------------------------------------------------------
-- 4. Template revision (same hash as integration_export_template_catalog)
-- ---------------------------------------------------------------------------
create or replace function private.care_template_revision(t public.care_templates)
returns text
language sql
immutable
set search_path = ''
as $$
  select 'sha256:' || encode(sha256(convert_to(jsonb_build_array(
    t.id, t.category, t.action_type, t.title, t.instruction,
    t.notification_title, t.default_times::text[], t.resource_refs,
    t.requires_resource, t.sort_order, t.is_active)::text, 'UTF8')), 'hex');
$$;

revoke execute on function private.care_template_revision(public.care_templates)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Upsert from the CRM
-- ---------------------------------------------------------------------------
-- Returns one of:
--   {"status":"applied"|"unchanged","template_id","template_revision","crm_revision"}
--   {"status":"stale","template_id","stored_crm_revision"}
--   {"status":"rejected","code":<code>,"details":{...}}
-- Codes: crm_not_master, invalid_template, invalid_template_id,
--        invalid_parameters, invalid_resource_ref, category_mismatch.
create or replace function public.integration_upsert_template(
  p_actor_user_id uuid,
  p_template jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id text := btrim(coalesce(p_template ->> 'template_id', ''));
  v_rev integer;
  v_category text := p_template ->> 'category';
  v_action_type text := p_template ->> 'action_type';
  v_title text := btrim(coalesce(p_template ->> 'title', ''));
  v_instruction text := btrim(coalesce(p_template ->> 'instruction', ''));
  v_notification text := nullif(btrim(coalesce(p_template ->> 'notification_title', '')), '');
  v_active boolean;
  v_requires boolean;
  v_sort integer;
  v_staff text := btrim(coalesce(p_template #>> '{updated_by,crm_staff_id}', ''));
  v_declared text[] := '{}';
  v_used text[] := '{}';
  v_refs text[] := '{}';
  v_bad_refs text[] := '{}';
  v_ref jsonb;
  v_ref_text text;
  v_param jsonb;
  v_before public.care_templates;
  v_saved public.care_templates;
  v_existing boolean;
begin
  perform private.require_integration_actor(p_actor_user_id);

  if private.templates_master() <> 'crm' then
    return jsonb_build_object('status', 'rejected', 'code', 'crm_not_master',
      'details', jsonb_build_object('info', 'The app is still the template master.'));
  end if;

  if p_template is null or jsonb_typeof(p_template) <> 'object'
     or p_template ->> 'schema_version' is distinct from '1.0'
     or jsonb_typeof(p_template -> 'crm_revision') <> 'number'
     or jsonb_typeof(p_template -> 'active') <> 'boolean'
     or jsonb_typeof(coalesce(p_template -> 'parameters', 'null')) <> 'array'
     or jsonb_typeof(coalesce(p_template -> 'resource_refs', 'null')) <> 'array'
     or v_staff = '' or char_length(v_staff) > 128
     or v_category is null or v_category not in ('amal', 'supplement', 'bath', 'audio', 'special')
     or v_action_type is null or v_action_type not in ('amal', 'supplement', 'bath', 'audio')
     or char_length(v_title) not between 1 and 120
     or char_length(v_instruction) not between 1 and 2000
     or (v_notification is not null and char_length(v_notification) > 120)
     or jsonb_array_length(p_template -> 'parameters') > 3
     or jsonb_array_length(p_template -> 'resource_refs') > 16 then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_template',
      'details', jsonb_build_object('template_id', v_id));
  end if;

  if v_id !~ '^([a-z][0-9]{2}|crm-[a-z0-9][a-z0-9_-]{0,59})$' then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_template_id',
      'details', jsonb_build_object('template_id', v_id));
  end if;

  v_rev := (p_template ->> 'crm_revision')::numeric::integer;
  if v_rev < 1 or (p_template ->> 'crm_revision')::numeric <> v_rev then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_template',
      'details', jsonb_build_object('template_id', v_id, 'field', 'crm_revision'));
  end if;
  v_active := (p_template ->> 'active')::boolean;
  v_requires := coalesce((p_template ->> 'requires_resource')::boolean, false);
  if p_template ? 'sort_order' and jsonb_typeof(p_template -> 'sort_order') <> 'number' then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_template',
      'details', jsonb_build_object('template_id', v_id, 'field', 'sort_order'));
  end if;
  v_sort := (p_template ->> 'sort_order')::numeric::integer;
  if v_sort is not null and v_sort not between 0 and 100000 then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_template',
      'details', jsonb_build_object('template_id', v_id, 'field', 'sort_order'));
  end if;

  -- Placeholders: declared parameters must match the instruction exactly.
  for v_param in select value from jsonb_array_elements(p_template -> 'parameters') loop
    if jsonb_typeof(v_param) <> 'object'
       or not coalesce((v_param ->> 'name', v_param ->> 'placeholder') in (
         ('count', '{বার}'), ('days', '{দিন}'), ('minutes', '{মিনিট}')), false)
       or (v_param ->> 'placeholder') = any (v_declared) then
      return jsonb_build_object('status', 'rejected', 'code', 'invalid_parameters',
        'details', jsonb_build_object('template_id', v_id));
    end if;
    v_declared := v_declared || (v_param ->> 'placeholder');
  end loop;
  select coalesce(array_agg(ph), '{}') into v_used
  from unnest(array['{বার}', '{দিন}', '{মিনিট}']) ph
  where position(ph in v_instruction) > 0;
  if not (v_used @> v_declared and v_declared @> v_used) then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_parameters',
      'details', jsonb_build_object('template_id', v_id,
        'declared', to_jsonb(v_declared), 'in_instruction', to_jsonb(v_used)));
  end if;

  -- Resource refs: only what GET /resources lists. All or nothing.
  for v_ref in select value from jsonb_array_elements(p_template -> 'resource_refs') loop
    v_ref_text := btrim(coalesce(v_ref ->> 'ref', ''));
    if jsonb_typeof(v_ref) <> 'object' then
      v_bad_refs := v_bad_refs || coalesce(v_ref::text, 'null');
    elsif v_ref ->> 'kind' = 'quran_surah' then
      if v_ref_text !~ '^quran:[0-9]{1,3}$'
         or split_part(v_ref_text, ':', 2)::integer not between 1 and 114 then
        v_bad_refs := v_bad_refs || v_ref_text;
      end if;
    elsif v_ref ->> 'kind' = 'content_slug' then
      if v_ref_text !~ '^[a-z0-9][a-z0-9-]{0,119}$' or not exists (
        select 1 from public.content_items ci
        where ci.slug = v_ref_text
          and ci.status = 'published'
          and ci.visibility in ('public', 'patient_only', 'assigned_only')
          and not (ci.visibility = 'assigned_only' and ci.type in ('dua', 'amal', 'audio'))
      ) then
        v_bad_refs := v_bad_refs || v_ref_text;
      end if;
    else
      v_bad_refs := v_bad_refs || v_ref_text;
    end if;
    if not (v_ref_text = any (v_refs)) then
      v_refs := v_refs || v_ref_text;
    end if;
  end loop;
  if cardinality(v_bad_refs) > 0 then
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_resource_ref',
      'details', jsonb_build_object('template_id', v_id, 'refs', to_jsonb(v_bad_refs)));
  end if;

  -- Ordering: one writer per template at a time.
  perform pg_advisory_xact_lock(hashtextextended('care_template:' || v_id, 0));
  select * into v_before from public.care_templates ct where ct.id = v_id for update;
  v_existing := found;

  if v_existing and v_before.category <> v_category then
    -- Changing category would change what the id means; use a new template.
    return jsonb_build_object('status', 'rejected', 'code', 'category_mismatch',
      'details', jsonb_build_object('template_id', v_id, 'stored_category', v_before.category));
  end if;
  if not v_existing and v_id !~ '^crm-' then
    -- Seeded ids are created by the app only; the CRM creates crm-<id>.
    return jsonb_build_object('status', 'rejected', 'code', 'invalid_template_id',
      'details', jsonb_build_object('template_id', v_id, 'info', 'unknown seeded id'));
  end if;
  if v_existing and v_before.crm_revision is not null and v_rev <= v_before.crm_revision then
    return jsonb_build_object('status', 'stale', 'template_id', v_id,
      'stored_crm_revision', v_before.crm_revision,
      'template_revision', private.care_template_revision(v_before));
  end if;

  if v_existing
     and v_before.action_type = v_action_type
     and v_before.title = v_title
     and v_before.instruction = v_instruction
     and v_before.notification_title is not distinct from v_notification
     and v_before.resource_refs = v_refs
     and v_before.requires_resource = v_requires
     and v_before.sort_order = coalesce(v_sort, v_before.sort_order)
     and v_before.is_active = v_active then
    update public.care_templates
       set crm_revision = v_rev, managed_by = 'crm'
     where id = v_id
     returning * into v_saved;
    return jsonb_build_object('status', 'unchanged', 'template_id', v_id,
      'crm_revision', v_rev, 'template_revision', private.care_template_revision(v_saved));
  end if;

  -- default_times are not part of the CRM template: raqis give the reminder
  -- times in each prescription. Existing defaults are kept as they are.
  insert into public.care_templates as ct (
    id, category, title, instruction, notification_title, action_type,
    default_times, resource_refs, requires_resource, sort_order, is_active,
    updated_by, crm_revision, managed_by
  ) values (
    v_id, v_category, v_title, v_instruction, v_notification, v_action_type,
    '{}', v_refs, v_requires,
    coalesce(v_sort, (select coalesce(max(o.sort_order), 0) + 10
                      from public.care_templates o where o.category = v_category)),
    v_active, p_actor_user_id, v_rev, 'crm'
  )
  on conflict (id) do update set
    title = excluded.title,
    instruction = excluded.instruction,
    notification_title = excluded.notification_title,
    action_type = excluded.action_type,
    resource_refs = excluded.resource_refs,
    requires_resource = excluded.requires_resource,
    sort_order = coalesce(v_sort, ct.sort_order),
    is_active = excluded.is_active,
    updated_at = now(),
    updated_by = excluded.updated_by,
    crm_revision = excluded.crm_revision,
    managed_by = 'crm'
  returning * into v_saved;

  insert into public.admin_audit_logs (actor_user_id, action, entity_type, entity_id, metadata)
  values (
    p_actor_user_id,
    case when v_existing then 'care_template.crm_updated' else 'care_template.crm_created' end,
    'care_template',
    null,
    jsonb_build_object(
      'template_id', v_saved.id,
      'crm_revision', v_rev,
      'crm_staff_id', v_staff,
      'crm_updated_at', p_template ->> 'updated_at',
      'before', case when v_existing then to_jsonb(v_before) else null end,
      'after', to_jsonb(v_saved)
    )
  );

  return jsonb_build_object('status', 'applied', 'template_id', v_id,
    'crm_revision', v_rev, 'template_revision', private.care_template_revision(v_saved));
end;
$$;

revoke all on function public.integration_upsert_template(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.integration_upsert_template(uuid, jsonb) to service_role;

-- ---------------------------------------------------------------------------
-- 6. Resources a template may link to
-- ---------------------------------------------------------------------------
-- Titles and kinds only: no body, Arabic or translation text, no URLs.
-- Surahs are listed by number; the app shows the verified text itself.
create or replace function public.integration_export_resources(
  p_updated_since timestamptz default null,
  p_after_ref text default null,
  p_limit integer default 200
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  page_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_items jsonb;
  v_count integer;
  v_version text;
  v_next text;
begin
  with rows as (
    select
      'content_slug'::text as kind,
      ci.slug as ref,
      coalesce(nullif(btrim(ci.title_bn), ''), ci.title) as title,
      ci.title as title_en,
      ci.type::text as resource_type,
      cc.slug as category,
      true as active,
      ci.updated_at
    from public.content_items ci
    left join public.content_categories cc on cc.id = ci.category_id
    where ci.status = 'published'
      and ci.visibility in ('public', 'patient_only', 'assigned_only')
      -- Superseded dua/amal/audio were retired to assigned_only (20261123090000).
      and not (ci.visibility = 'assigned_only' and ci.type in ('dua', 'amal', 'audio'))
    union all
    select 'quran_surah', 'quran:' || n, 'সূরা ' || n, 'Surah ' || n, 'quran', 'quran',
      true, '2026-12-15 00:00:00+00'::timestamptz
    from generate_series(1, 114) n
  )
  select
    encode(sha256(convert_to(coalesce(string_agg(
      jsonb_build_array(r.kind, r.ref, r.title, r.resource_type, r.category)::text,
      '|' order by r.ref), ''), 'UTF8')), 'hex')
  into v_version
  from rows r;

  with rows as (
    select
      'content_slug'::text as kind,
      ci.slug as ref,
      coalesce(nullif(btrim(ci.title_bn), ''), ci.title) as title,
      ci.title as title_en,
      ci.type::text as resource_type,
      cc.slug as category,
      ci.updated_at
    from public.content_items ci
    left join public.content_categories cc on cc.id = ci.category_id
    where ci.status = 'published'
      and ci.visibility in ('public', 'patient_only', 'assigned_only')
      -- Superseded dua/amal/audio were retired to assigned_only (20261123090000).
      and not (ci.visibility = 'assigned_only' and ci.type in ('dua', 'amal', 'audio'))
    union all
    select 'quran_surah', 'quran:' || n, 'সূরা ' || n, 'Surah ' || n, 'quran', 'quran',
      '2026-12-15 00:00:00+00'::timestamptz
    from generate_series(1, 114) n
  ), page as (
    select * from rows r
    where (p_updated_since is null or r.updated_at > p_updated_since)
      and (p_after_ref is null or r.ref > p_after_ref)
    order by r.ref
    limit page_limit
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'kind', p.kind, 'ref', p.ref, 'title', p.title, 'title_en', p.title_en,
      'resource_type', p.resource_type, 'category', p.category, 'active', true,
      'updated_at', to_char(p.updated_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
    ) order by p.ref), '[]'::jsonb), count(*)::integer
  into v_items, v_count
  from page p;

  if v_count = page_limit then
    v_next := v_items -> (v_count - 1) ->> 'ref';
  end if;

  return jsonb_build_object(
    'schema_version', '1.0',
    'resources_version', 'sha256:' || v_version,
    'generated_at', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'sync_mode', case when p_updated_since is null then 'full' else 'incremental' end,
    'next_cursor', v_next,
    'resources', v_items
  );
end;
$$;

revoke all on function public.integration_export_resources(timestamptz, text, integer)
  from public, anon, authenticated;
grant execute on function public.integration_export_resources(timestamptz, text, integer)
  to service_role;

comment on function public.integration_export_resources(timestamptz, text, integer) is
  'Service-role only. Linkable resources (titles only) for CRM template editing.';

-- ---------------------------------------------------------------------------
-- 7. Prescriptions: revision mismatch rejects while the CRM is master
-- ---------------------------------------------------------------------------
-- Same body as 20261120110000_crm_integration_core.sql except the
-- template_revision check. Grants are kept by create or replace.
create or replace function public.integration_apply_prescription_event(
  p_actor_user_id uuid,
  p_event jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev_id text := p_event ->> 'event_id';
  ev_type text := p_event ->> 'event_type';
  rx jsonb := p_event -> 'prescription';
  pt jsonb := p_event -> 'patient';
  ph text;
  inbox public.integration_inbox%rowtype;
  v_patient uuid;
  v_family_crm text;
  v_actual_family_crm text;
  v_rx_id text := rx ->> 'crm_prescription_id';
  v_version integer;
  v_prescription public.prescriptions%rowtype;
  v_latest integer;
  v_start date;
  v_end date;
  v_plan public.care_plans%rowtype;
  v_old_plan uuid;
  v_next_plan_version integer;
  item jsonb;
  tpl public.care_templates%rowtype;
  tpl_revision text;
  v_times text[];
  t text;
  v_text text;
  v_title text;
  v_count integer;
  v_minutes integer;
  v_days integer;
  v_freq jsonb;
  v_item_start date;
  v_item_end date;
  v_action_id uuid;
  v_sort integer := 0;
  seen_items text[] := '{}';
  ref text;
  v_content uuid;
  v_ref_sort integer;
  warnings jsonb := '[]'::jsonb;
  action_count integer := 0;
  raw_lines text[] := '{}';
  result jsonb;
  surah_no integer;
begin
  if p_actor_user_id is null or not exists (
    select 1 from public.user_roles
    where user_id = p_actor_user_id and role::text in ('super_admin', 'raqi')
  ) then
    raise exception 'A staff service actor is required.' using errcode = '42501';
  end if;
  if ev_id is null or btrim(ev_id) = '' or ev_type is null then
    raise exception 'event_id and event_type are required.' using errcode = '22023';
  end if;

  ph := encode(sha256(convert_to(p_event::text, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(hashtextextended('crm-event:' || ev_id, 0));

  select * into inbox from public.integration_inbox
  where source = 'crm' and event_id = ev_id;
  if found then
    if inbox.payload_hash <> ph then
      return jsonb_build_object('status', 'rejected', 'code', 'event_id_reuse_conflict');
    end if;
    if inbox.status in ('applied', 'stale') then
      return inbox.result || jsonb_build_object('replayed', true);
    end if;
    -- A previously rejected event is re-evaluated (e.g. after mapping).
  end if;

  if ev_type not in ('prescription.issued', 'prescription.updated', 'prescription.cancelled')
     or p_event ->> 'schema_version' is distinct from '1.0'
     or rx is null or pt is null or v_rx_id is null or btrim(v_rx_id) = ''
     or (rx ->> 'version') is null or (rx ->> 'version') !~ '^[0-9]{1,6}$'
     or (pt ->> 'crm_patient_id') is null then
    return private.integration_reject(ev_id, coalesce(ev_type, 'unknown'), ph, p_event, 'invalid_event');
  end if;
  v_version := (rx ->> 'version')::integer;
  if v_version < 1 then
    return private.integration_reject(ev_id, ev_type, ph, p_event, 'invalid_event');
  end if;

  -- Identity: explicit mapping only. Never matched by phone or name.
  select patient_id into v_patient from public.patient_external_refs
  where source_system = 'crm_patient' and external_id = btrim(pt ->> 'crm_patient_id');
  if v_patient is null or not exists (
    select 1 from public.patients where id = v_patient and status = 'active'
  ) then
    return private.integration_reject(ev_id, ev_type, ph, p_event, 'patient_not_mapped',
      jsonb_build_object('crm_patient_id', pt ->> 'crm_patient_id'));
  end if;

  v_family_crm := nullif(btrim(pt ->> 'crm_family_id'), '');
  if v_family_crm is not null then
    select fa.crm_family_id into v_actual_family_crm
    from public.family_members fm
    join public.family_accounts fa on fa.id = fm.family_id
    where fm.patient_id = v_patient and fm.unlinked_at is null;
    if v_actual_family_crm is distinct from v_family_crm then
      return private.integration_reject(ev_id, ev_type, ph, p_event, 'family_mismatch',
        jsonb_build_object('crm_family_id', v_family_crm));
    end if;
  end if;

  select * into v_prescription from public.prescriptions
  where patient_id = v_patient and source_type = 'imported'
    and source_external_id = btrim(v_rx_id)
  for update;

  if found then
    select coalesce(max(version), 0) into v_latest
    from public.prescription_versions where prescription_id = v_prescription.id;
    if v_version <= v_latest then
      -- Out of order or already superseded: never overwrite a newer version.
      result := jsonb_build_object('status', 'stale', 'current_version', v_latest,
        'received_version', v_version);
      insert into public.integration_inbox
        (source, event_id, event_type, payload_hash, status, result, payload, processed_at)
      values ('crm', ev_id, ev_type, ph, 'stale', result, p_event, now())
      on conflict (source, event_id) do update
        set payload_hash = excluded.payload_hash, status = 'stale',
            result = excluded.result, payload = excluded.payload, processed_at = now();
      return result;
    end if;
  end if;

  -- ---------------- cancellation ----------------
  if ev_type = 'prescription.cancelled' then
    if v_prescription.id is null then
      return private.integration_reject(ev_id, ev_type, ph, p_event, 'prescription_not_found');
    end if;
    update public.care_plans set status = 'inactive'
    where patient_id = v_patient and prescription_id = v_prescription.id
      and status = 'active';
    insert into public.prescription_versions
      (prescription_id, version, raw_text, visibility, change_note, created_by)
    values (v_prescription.id, v_version, 'Cancelled by clinic', 'patient',
      'cancelled', p_actor_user_id);
    update public.prescriptions set archived_at = now() where id = v_prescription.id;

    insert into public.admin_audit_logs
      (actor_user_id, action, entity_type, entity_id, patient_id, metadata)
    values (p_actor_user_id, 'integration.prescription_cancelled', 'prescription',
      v_prescription.id, v_patient, jsonb_build_object('event_id', ev_id,
        'crm_prescription_id', v_rx_id, 'version', v_version));
    result := jsonb_build_object('status', 'applied', 'patient_id', v_patient,
      'prescription_id', v_prescription.id, 'version', v_version, 'care_plan_id', null);
    insert into public.integration_inbox
      (source, event_id, event_type, payload_hash, status, result, payload, processed_at)
    values ('crm', ev_id, ev_type, ph, 'applied', result, p_event, now())
    on conflict (source, event_id) do update
      set payload_hash = excluded.payload_hash, status = 'applied',
          result = excluded.result, payload = excluded.payload, processed_at = now();
    return result;
  end if;

  -- ---------------- issue / revise ----------------
  if coalesce(rx ->> 'status', 'issued') <> 'issued' then
    return private.integration_reject(ev_id, ev_type, ph, p_event, 'prescription_not_final');
  end if;
  if (rx ->> 'start_date') is null or (rx ->> 'start_date') !~ '^\d{4}-\d{2}-\d{2}$' then
    return private.integration_reject(ev_id, ev_type, ph, p_event, 'missing_start_date');
  end if;
  v_start := (rx ->> 'start_date')::date;
  v_end := nullif(rx ->> 'end_date', '')::date;
  if v_end is not null and v_end < v_start then
    return private.integration_reject(ev_id, ev_type, ph, p_event, 'invalid_date_range');
  end if;
  if jsonb_typeof(p_event -> 'items') is distinct from 'array'
     or jsonb_array_length(p_event -> 'items') = 0 then
    return private.integration_reject(ev_id, ev_type, ph, p_event, 'no_items');
  end if;

  -- New draft plan version; flipped to active after its actions are in place.
  select coalesce(max(version), 0) + 1 into v_next_plan_version
  from public.care_plans where patient_id = v_patient;

  if v_prescription.id is null then
    insert into public.prescriptions
      (patient_id, source_type, source_external_id, raw_text, session_date,
       visibility, created_by)
    values (v_patient, 'imported', btrim(v_rx_id), 'pending',
      nullif(rx ->> 'issued_at', '')::timestamptz::date, 'patient', p_actor_user_id)
    returning * into v_prescription;
  end if;

  insert into public.care_plans
    (patient_id, prescription_id, version, name, start_date, end_date, status, created_by)
  values (v_patient, v_prescription.id, v_next_plan_version,
    'Rx ' || btrim(v_rx_id) || ' v' || v_version, v_start, v_end, 'draft', p_actor_user_id)
  returning * into v_plan;

  for item in select * from jsonb_array_elements(p_event -> 'items') loop
    if (item ->> 'item_id') is null or (item ->> 'item_id') = ANY (seen_items)
       or (item ->> 'template_id') is null then
      raise exception 'REJECT:invalid_item' using errcode = 'P0001';
    end if;
    seen_items := seen_items || (item ->> 'item_id');

    select * into tpl from public.care_templates where id = item ->> 'template_id';
    if not found then
      raise exception 'REJECT:template_not_found:%', item ->> 'template_id' using errcode = 'P0001';
    end if;
    if not tpl.is_active then
      raise exception 'REJECT:template_inactive:%', tpl.id using errcode = 'P0001';
    end if;
    tpl_revision := 'sha256:' || encode(sha256(convert_to(jsonb_build_array(
      tpl.id, tpl.category, tpl.action_type, tpl.title, tpl.instruction,
      tpl.notification_title, tpl.default_times::text[], tpl.resource_refs,
      tpl.requires_resource, tpl.sort_order, tpl.is_active)::text, 'UTF8')), 'hex');
    if (item ->> 'template_revision') is not null
       and item ->> 'template_revision' <> tpl_revision then
      if private.templates_master() = 'crm' then
        -- The CRM is master: the raqi saw other text than the app has now.
        -- Reject so the CRM re-sends the template, then this event.
        raise exception 'REJECT:template_revision_mismatch:%', tpl.id using errcode = 'P0001';
      end if;
      warnings := warnings || jsonb_build_object('code', 'template_revision_mismatch',
        'item_id', item ->> 'item_id', 'template_id', tpl.id);
    end if;

    v_count := nullif(item ->> 'count', '')::integer;
    v_minutes := nullif(item ->> 'minutes', '')::integer;
    v_days := nullif(item ->> 'days', '')::integer;
    if coalesce(v_count, 1) < 1 or coalesce(v_minutes, 1) < 1 or coalesce(v_days, 1) < 1 then
      raise exception 'REJECT:invalid_parameter:%', item ->> 'item_id' using errcode = 'P0001';
    end if;

    v_text := coalesce(nullif(btrim(item ->> 'patient_instruction'), ''), tpl.instruction);
    v_title := coalesce(nullif(btrim(item ->> 'title'), ''), tpl.title);

    if position('{বার}' in v_text) > 0 then
      if v_count is null then
        raise exception 'REJECT:missing_parameter:%:count', item ->> 'item_id' using errcode = 'P0001';
      end if;
      v_text := replace(v_text, '{বার}', v_count::text);
    end if;
    if position('{মিনিট}' in v_text) > 0 then
      if v_minutes is null then
        raise exception 'REJECT:missing_parameter:%:minutes', item ->> 'item_id' using errcode = 'P0001';
      end if;
      v_text := replace(v_text, '{মিনিট}', v_minutes::text);
    end if;
    if position('{দিন}' in v_text) > 0 then
      if v_days is null then
        raise exception 'REJECT:missing_parameter:%:days', item ->> 'item_id' using errcode = 'P0001';
      end if;
      v_text := replace(v_text, '{দিন}', v_days::text);
    end if;

    v_freq := item -> 'frequency';
    if jsonb_typeof(v_freq) is distinct from 'object'
       or (v_freq ->> 'type') not in ('daily', 'weekly', 'dates') then
      raise exception 'REJECT:missing_frequency:%', item ->> 'item_id' using errcode = 'P0001';
    end if;

    v_item_start := coalesce(nullif(item ->> 'start_date', '')::date, v_start);
    v_item_end := case
      when (item ->> 'duration_days') is not null
        then v_item_start + ((item ->> 'duration_days')::integer - 1)
      else coalesce(nullif(item ->> 'end_date', '')::date, v_end) end;

    if jsonb_typeof(item -> 'reminder_times') is distinct from 'array' then
      raise exception 'REJECT:missing_reminder_times:%', item ->> 'item_id' using errcode = 'P0001';
    end if;
    select coalesce(array_agg(x order by x), '{}') into v_times
    from jsonb_array_elements_text(item -> 'reminder_times') x;
    if exists (select 1 from unnest(v_times) y where y !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$') then
      raise exception 'REJECT:invalid_reminder_time:%', item ->> 'item_id' using errcode = 'P0001';
    end if;
    if cardinality(v_times) = 0 then
      v_times := array[null::text];
    end if;

    raw_lines := raw_lines || (v_title || ' - ' || v_text);

    foreach t in array v_times loop
      insert into public.plan_actions
        (care_plan_id, type, title, instruction, count_target, duration_minutes,
         frequency_rule, exact_time, start_date, end_date, sort_order,
         review_status, reminder_enabled, notification_title, created_by)
      values (v_plan.id, tpl.action_type, v_title, v_text, v_count, v_minutes,
        v_freq, t::time, v_item_start, v_item_end, v_sort, 'approved',
        t is not null, tpl.notification_title, p_actor_user_id)
      returning id into v_action_id;
      v_sort := v_sort + 1;
      action_count := action_count + 1;

      -- Resource links: only published, patient-accessible content; anything
      -- else is skipped and reported, never invented.
      v_ref_sort := 0;
      for ref in
        select r from unnest(
          case when jsonb_typeof(item -> 'resource_refs') = 'array'
            then array(select jsonb_array_elements_text(item -> 'resource_refs'))
            else tpl.resource_refs end) r
      loop
        exit when v_ref_sort >= 15;
        if ref ~ '^quran:[0-9]+$' then
          surah_no := substring(ref from 7)::integer;
          if surah_no between 1 and 114 then
            insert into public.plan_action_quran_surahs
              (plan_action_id, surah_number, title, sort_order, created_by)
            values (v_action_id, surah_no, 'Surah ' || surah_no, v_ref_sort, p_actor_user_id)
            on conflict do nothing;
            v_ref_sort := v_ref_sort + 1;
          end if;
        else
          select ci.id into v_content from public.content_items ci
          where ci.slug = ref and ci.status = 'published'
            and ci.visibility in ('public', 'patient_only', 'assigned_only');
          if v_content is null then
            warnings := warnings || jsonb_build_object('code', 'resource_skipped',
              'ref', ref, 'item_id', item ->> 'item_id');
          else
            insert into public.plan_action_resources
              (plan_action_id, content_item_id, created_by, sort_order)
            values (v_action_id, v_content, p_actor_user_id, v_ref_sort)
            on conflict do nothing;
            v_ref_sort := v_ref_sort + 1;
          end if;
        end if;
      end loop;
    end loop;
  end loop;

  update public.prescriptions
  set raw_text = coalesce(nullif(btrim(rx ->> 'patient_visible_note'), ''),
        array_to_string(raw_lines, E'\n'))
  where id = v_prescription.id;
  insert into public.prescription_versions
    (prescription_id, version, raw_text, visibility, change_note, created_by)
  values (v_prescription.id, v_version,
    coalesce(nullif(btrim(rx ->> 'patient_visible_note'), ''), array_to_string(raw_lines, E'\n')),
    'patient', ev_type, p_actor_user_id);

  -- Publish: previous active plan becomes inactive (existing trigger cancels
  -- its future pending tasks and scheduled reminders).
  select id into v_old_plan from public.care_plans
  where patient_id = v_patient and status = 'active';
  update public.care_plans set status = 'inactive'
  where patient_id = v_patient and status = 'active';
  update public.care_plans
  set status = 'active', published_at = now(), published_by = p_actor_user_id
  where id = v_plan.id;

  insert into public.admin_audit_logs
    (actor_user_id, action, entity_type, entity_id, patient_id, metadata)
  values (p_actor_user_id, 'integration.prescription_applied', 'care_plan',
    v_plan.id, v_patient, jsonb_build_object('event_id', ev_id,
      'crm_prescription_id', v_rx_id, 'version', v_version,
      'plan_version', v_next_plan_version, 'actions', action_count,
      'replaced_plan_id', v_old_plan));

  result := jsonb_build_object('status', 'applied', 'patient_id', v_patient,
    'prescription_id', v_prescription.id, 'version', v_version,
    'care_plan_id', v_plan.id, 'care_plan_version', v_next_plan_version,
    'actions_created', action_count, 'warnings', warnings);
  insert into public.integration_inbox
    (source, event_id, event_type, payload_hash, status, result, payload, processed_at)
  values ('crm', ev_id, ev_type, ph, 'applied', result, p_event, now())
  on conflict (source, event_id) do update
    set payload_hash = excluded.payload_hash, status = 'applied',
        result = excluded.result, payload = excluded.payload, processed_at = now();
  return result;

exception
  when sqlstate 'P0001' then
    -- Business rejection raised from inside the item loop: everything done
    -- for this event is rolled back (implicit subtransaction), then recorded.
    if sqlerrm like 'REJECT:%' then
      return private.integration_reject(ev_id, ev_type, ph, p_event,
        split_part(substring(sqlerrm from 8), ':', 1),
        jsonb_build_object('info', substring(sqlerrm from 8)));
    end if;
    raise;
end;
$$;

-- Post-checks: abort (roll back) if anything is off.
do $$
declare changed int;
begin
  if private.templates_master() <> 'app' then
    raise exception 'POST-CHECK FAILED: the flag must start as app.';
  end if;
  select count(*) into changed
  from template_master_before b
  join public.care_templates t on t.id = b.id
  where 'sha256:' || b.private_rev <> private.care_template_revision(t);
  if changed <> 0 then
    raise exception 'POST-CHECK FAILED: % template revisions changed', changed;
  end if;
  if exists (select 1 from public.care_templates where managed_by <> 'app' or crm_revision is not null) then
    raise exception 'POST-CHECK FAILED: templates were marked as CRM managed.';
  end if;
  if (public.integration_export_resources(null, null, 500) -> 'resources') is null then
    raise exception 'POST-CHECK FAILED: resources export did not run.';
  end if;
end $$;

do $$
begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    insert into supabase_migrations.schema_migrations (version, name)
    values ('20261215090000', 'crm_template_master_20261215')
    on conflict (version) do nothing;
  end if;
end $$;

commit;
select 'APPLIED OK' as result,
  (select count(*) from public.care_templates) as templates,
  private.templates_master() as templates_master;
