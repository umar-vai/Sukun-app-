#!/usr/bin/env bash
# Builds the Production scripts for the CRM template master migration
# (20261215090000_crm_template_master). Nothing here runs by itself: the owner
# runs the dry run first, reviews its report, then runs the apply.
#
#   scripts/integrations/build_template_master_apply.sh dryrun > docs/integrations/production_template_master_dryrun.sql
#   scripts/integrations/build_template_master_apply.sh apply  > docs/integrations/production_template_master_apply.sql
#
# The migration leaves templates_master = 'app': the in-app editor keeps
# working and CRM template writes answer crm_not_master until the cutover.
set -euo pipefail
cd "$(dirname "$0")/../.."
mode="${1:?dryrun or apply}"
case "$mode" in dryrun|apply) ;; *) echo "dryrun or apply" >&2; exit 2 ;; esac
mig=supabase/migrations/20261215090000_crm_template_master.sql

if [ "$mode" = dryrun ]; then
  echo "-- DRY RUN. Safe: everything is rolled back at the end. Paste the last result to the developer/agent."
else
  echo "-- REAL APPLY. Run once in the Production SQL editor after the dry run report was reviewed and a backup exists."
  echo "-- Any error aborts the whole transaction and nothing is kept."
fi
cat <<'SQL'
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
SQL
cat "$mig"
cat <<'SQL'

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
SQL
if [ "$mode" = apply ]; then
cat <<'SQL'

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
SQL
else
cat <<'SQL'

select 'DRY RUN OK (rolled back)' as result,
  (select count(*) from public.care_templates) as templates,
  (select count(*) from template_master_before) as templates_checked,
  private.templates_master() as templates_master,
  jsonb_array_length(public.integration_export_resources(null, null, 500) -> 'resources') as resources_first_page;
rollback;
SQL
fi
