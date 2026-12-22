-- CRM as template master: flag, upsert ordering, validation, editor lock,
-- resources export, prescription revision check.
begin;

create extension if not exists pgtap with schema extensions;
select plan(33);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-4000-8000-000000000c01', '+8801700000c01', '{}'::jsonb),
  ('00000000-0000-4000-8000-000000000c02', '+8801700000c02', '{}'::jsonb),
  ('00000000-0000-4000-8000-000000000c03', '+8801700000c03', '{}'::jsonb);
insert into public.user_roles (user_id, role, granted_by) values
  ('00000000-0000-4000-8000-000000000c01', 'super_admin', '00000000-0000-4000-8000-000000000c01'),
  ('00000000-0000-4000-8000-000000000c02', 'patient', '00000000-0000-4000-8000-000000000c01'),
  ('00000000-0000-4000-8000-000000000c03', 'raqi', '00000000-0000-4000-8000-000000000c01');
insert into public.patients (id, user_id, patient_code, full_name, created_by) values
  ('10000000-0000-4000-8000-0000000ca001', '00000000-0000-4000-8000-000000000c02', 'CTM-1', 'Patient One', '00000000-0000-4000-8000-000000000c01');

insert into public.content_items (
  id, type, title, title_bn, slug, visibility, status, published_at, created_by, updated_by, body
) values
  ('00000000-0000-4000-8000-00000000c101', 'dua', 'Test dua', 'পরীক্ষা দোয়া', 'ctm-dua',
   'public', 'published', now(), '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000c01', 'secret body'),
  ('00000000-0000-4000-8000-00000000c102', 'article', 'Staff note', null, 'ctm-staff',
   'staff_only', 'published', now(), '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000c01', null),
  ('00000000-0000-4000-8000-00000000c103', 'article', 'Draft', null, 'ctm-draft',
   'public', 'draft', null, '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000c01', null),
  ('00000000-0000-4000-8000-00000000c104', 'audio', 'Retired audio', null, 'ctm-retired',
   'assigned_only', 'published', now(), '00000000-0000-4000-8000-000000000c01', '00000000-0000-4000-8000-000000000c01', null);

create function pg_temp.up(t jsonb) returns jsonb language sql as $$
  select public.integration_upsert_template('00000000-0000-4000-8000-000000000c03', t)
$$;
create function pg_temp.tpl(id text, rev int, extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object(
    'schema_version', '1.0', 'template_id', id, 'crm_revision', rev,
    'updated_at', '2026-12-21T09:00:00+06:00',
    'updated_by', jsonb_build_object('crm_staff_id', 'CRM-S-17'),
    'category', 'amal', 'action_type', 'amal',
    'title', 'নতুন আমল', 'instruction', 'প্রতিদিন {বার} বার পড়বেন।',
    'notification_title', null,
    'parameters', '[{"name":"count","placeholder":"{বার}","type":"integer","required":true}]'::jsonb,
    'resource_refs', '[{"kind":"content_slug","ref":"ctm-dua"},{"kind":"quran_surah","ref":"quran:112"}]'::jsonb,
    'requires_resource', false, 'sort_order', 900, 'active', true) || extra
$$;

-- Flag starts as app.
select is(public.care_templates_managed_by_crm(), false, 'the app is master until the cutover');
select is(pg_temp.up(pg_temp.tpl('crm-new-1', 1)) ->> 'code', 'crm_not_master',
  'CRM writes are refused before the cutover');

update private.integration_flags set value = 'crm' where key = 'templates_master';
select is(public.care_templates_managed_by_crm(), true, 'cutover flag switches to the CRM');

-- Create.
select is(pg_temp.up(pg_temp.tpl('crm-new-1', 1)) ->> 'status', 'applied', 'a CRM template is created');
select results_eq($$select managed_by, crm_revision, resource_refs from public.care_templates where id = 'crm-new-1'$$,
  $$values ('crm'::text, 1, array['ctm-dua', 'quran:112']::text[])$$, 'stored with revision, owner and refs');
select is((pg_temp.up(pg_temp.tpl('crm-new-1', 2)) ->> 'status'), 'unchanged', 'same content with a newer revision is unchanged');
select is((pg_temp.up(pg_temp.tpl('crm-new-1', 2, '{"title":"পুরনো"}')) ->> 'status'), 'stale', 'equal revision is stale');
select is((pg_temp.up(pg_temp.tpl('crm-new-1', 1, '{"title":"পুরনো"}')) ->> 'status'), 'stale', 'older revision is stale');
select is((select title from public.care_templates where id = 'crm-new-1'), 'নতুন আমল', 'stale pushes change nothing');
select is((pg_temp.up(pg_temp.tpl('crm-new-1', 3, '{"title":"হালনাগাদ"}')) ->> 'status'), 'applied', 'a newer revision is applied');
select is((select title from public.care_templates where id = 'crm-new-1'), 'হালনাগাদ', 'the change is live at once');
select is((pg_temp.up(pg_temp.tpl('crm-new-1', 3, '{"title":"হালনাগাদ"}')) ->> 'template_revision'),
  (select template_revision from (select (public.integration_export_template_catalog() -> 'templates') t) x,
     jsonb_to_recordset(x.t) as r(template_id text, template_revision text) where template_id = 'crm-new-1'),
  'the returned revision equals the catalog revision');
select is((select count(*) from public.admin_audit_logs where action like 'care_template.crm_%'
           and metadata ->> 'template_id' = 'crm-new-1' and metadata ->> 'crm_staff_id' = 'CRM-S-17'),
  2::bigint, 'every applied change is audited with the CRM staff id');

-- Update a seeded template, keep its default times.
select is((pg_temp.up(pg_temp.tpl('a01', 1, jsonb_build_object('category', 'amal', 'sort_order', 10))) ->> 'status'),
  'applied', 'a seeded template can be updated from the CRM');
select isnt((select cardinality(default_times) from public.care_templates where id = 'a01'), null,
  'default times of a seeded template are kept');
select is((pg_temp.up(pg_temp.tpl('a99', 1)) ->> 'code'), 'invalid_template_id', 'the CRM cannot invent seeded ids');
select is((pg_temp.up(pg_temp.tpl('Bad Id', 1)) ->> 'code'), 'invalid_template_id', 'bad ids are refused');
select is((pg_temp.up(pg_temp.tpl('a01', 5, '{"category":"bath","action_type":"bath"}')) ->> 'code'),
  'category_mismatch', 'a template cannot move to another category');

-- Validation: placeholders and refs.
select is((pg_temp.up(pg_temp.tpl('crm-new-2', 1, '{"parameters":[]}')) ->> 'code'), 'invalid_parameters',
  'an undeclared placeholder is refused');
select is((pg_temp.up(pg_temp.tpl('crm-new-2', 1, '{"instruction":"প্রতিদিন পড়বেন।"}')) ->> 'code'), 'invalid_parameters',
  'a declared parameter missing from the text is refused');
select is((pg_temp.up(pg_temp.tpl('crm-new-2', 1, '{"parameters":[{"name":"days","placeholder":"{বার}","type":"integer","required":true}]}')) ->> 'code'),
  'invalid_parameters', 'a wrong name and placeholder pair is refused');
select is((pg_temp.up(pg_temp.tpl('crm-new-2', 1, '{"resource_refs":[{"kind":"content_slug","ref":"ctm-staff"},{"kind":"content_slug","ref":"ctm-draft"},{"kind":"content_slug","ref":"ctm-retired"},{"kind":"quran_surah","ref":"quran:115"}]}')) -> 'details' -> 'refs'),
  '["ctm-staff","ctm-draft","ctm-retired","quran:115"]'::jsonb, 'staff only, draft, retired and bad surah refs are all listed');
select is((select count(*) from public.care_templates where id = 'crm-new-2'), 0::bigint, 'refused saves write nothing');

-- Resources export.
select is((select count(*) from jsonb_array_elements(public.integration_export_resources(null, null, 500) -> 'resources') r
           where r ->> 'ref' in ('ctm-staff', 'ctm-draft', 'ctm-retired')), 0::bigint,
  'staff only, draft and retired items are never listed');
select is((select r ->> 'title' from jsonb_array_elements(public.integration_export_resources(null, null, 500) -> 'resources') r
           where r ->> 'ref' = 'ctm-dua'), 'পরীক্ষা দোয়া', 'a published item is listed with its Bangla title');
select is((select count(*) from jsonb_array_elements(public.integration_export_resources(null, null, 500) -> 'resources') r
           where r ->> 'kind' = 'quran_surah'), 114::bigint, 'all 114 surahs are listed');
select ok(position('secret body' in public.integration_export_resources(null, null, 500)::text) = 0, 'no body text is exported');
select is((public.integration_export_resources(null, null, 2) ->> 'next_cursor') is not null, true, 'paging returns a cursor');

-- In-app editor is locked while the CRM is master.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000c01', true);
select throws_ok($$select public.admin_save_care_template('{"id":"a02","category":"amal","title":"x","instruction":"y"}'::jsonb)$$,
  '42501', null, 'the in-app editor cannot write while the CRM is master');
reset role;

-- Prescription with an old revision is rejected while the CRM is master.
select lives_ok($$select public.integration_link_patient('00000000-0000-4000-8000-000000000c03', '10000000-0000-4000-8000-0000000ca001', 'CRM-CTM-1')$$,
  'patient is linked');
select is((public.integration_apply_prescription_event('00000000-0000-4000-8000-000000000c03', jsonb_build_object(
  'schema_version', '1.0', 'event_id', 'ctm-ev-1', 'event_type', 'prescription.issued',
  'patient', jsonb_build_object('crm_patient_id', 'CRM-CTM-1'),
  'prescription', jsonb_build_object('crm_prescription_id', 'RX-CTM', 'version', 1, 'status', 'issued',
    'start_date', current_date::text, 'timezone', 'Asia/Dhaka'),
  'items', jsonb_build_array(jsonb_build_object('item_id', 'L1', 'template_id', 'crm-new-1',
    'template_revision', 'sha256:old', 'count', 3,
    'frequency', '{"type":"daily","interval":1}'::jsonb, 'reminder_times', '["07:00"]'::jsonb)))) ->> 'code'),
  'template_revision_mismatch', 'an outdated template revision is rejected, not applied');
select is((public.integration_apply_prescription_event('00000000-0000-4000-8000-000000000c03', jsonb_build_object(
  'schema_version', '1.0', 'event_id', 'ctm-ev-1', 'event_type', 'prescription.issued',
  'patient', jsonb_build_object('crm_patient_id', 'CRM-CTM-1'),
  'prescription', jsonb_build_object('crm_prescription_id', 'RX-CTM', 'version', 1, 'status', 'issued',
    'start_date', current_date::text, 'timezone', 'Asia/Dhaka'),
  'items', jsonb_build_array(jsonb_build_object('item_id', 'L1', 'template_id', 'crm-new-1',
    'template_revision', (select private.care_template_revision(t) from public.care_templates t where t.id = 'crm-new-1'),
    'count', 3,
    'frequency', '{"type":"daily","interval":1}'::jsonb, 'reminder_times', '["07:00"]'::jsonb)))) ->> 'code'),
  'event_id_reuse_conflict', 'a corrected body under the rejected event id is a reuse conflict');

select is((public.integration_apply_prescription_event('00000000-0000-4000-8000-000000000c03', jsonb_build_object(
  'schema_version', '1.0', 'event_id', 'ctm-ev-2', 'event_type', 'prescription.issued',
  'patient', jsonb_build_object('crm_patient_id', 'CRM-CTM-1'),
  'prescription', jsonb_build_object('crm_prescription_id', 'RX-CTM', 'version', 1, 'status', 'issued',
    'start_date', current_date::text, 'timezone', 'Asia/Dhaka'),
  'items', jsonb_build_array(jsonb_build_object('item_id', 'L1', 'template_id', 'crm-new-1',
    'template_revision', (select private.care_template_revision(t) from public.care_templates t where t.id = 'crm-new-1'),
    'count', 3,
    'frequency', '{"type":"daily","interval":1}'::jsonb, 'reminder_times', '["07:00"]'::jsonb)))) ->> 'status'),
  'applied', 'the corrected event is applied with a new event id at once');

select * from finish();
rollback;
