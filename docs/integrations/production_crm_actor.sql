-- Production: the service account the crm-integration function acts as.
-- Run once in the Production SQL editor. No password: nobody can sign in with
-- it. Role raqi (allowed by private.require_integration_actor), never
-- super_admin. Copy the returned id into the function secret
-- CRM_INTEGRATION_ACTOR_USER_ID. Safe to run twice.
begin;
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous
)
select '00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated',
  'crm-integration-actor@sukunlife.invalid', '', now(),
  '{"provider":"email","providers":["email"],"service_actor":true}'::jsonb,
  '{"full_name":"CRM Integration"}'::jsonb, now(), now(), false, false
where not exists (select 1 from auth.users where email = 'crm-integration-actor@sukunlife.invalid');

insert into public.user_roles (user_id, role)
select id, 'raqi'::public.app_role from auth.users
where email = 'crm-integration-actor@sukunlife.invalid'
on conflict do nothing;

-- A sign-up trigger may add the member role; the service account must not have it.
delete from public.user_roles
where role::text = 'member'
  and user_id = (select id from auth.users where email = 'crm-integration-actor@sukunlife.invalid');
commit;

select u.id as crm_integration_actor_user_id, array_agg(r.role::text) as roles
from auth.users u join public.user_roles r on r.user_id = u.id
where u.email = 'crm-integration-actor@sukunlife.invalid'
group by u.id;
