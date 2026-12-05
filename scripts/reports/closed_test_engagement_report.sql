-- Closed test engagement report (READ ONLY).
-- Run in the Supabase SQL Editor (postgres role). No writes, no migration.
-- Counts only; no prescription text or clinical notes are selected.
--
-- 1) Put your 12 to 30 tester sign-in emails below (lowercase).
--    Leave the array empty to report on every non-admin account.
-- 2) Set the test window start (the day 12 testers opted in on Play).

with params as (
  select
    array[]::text[]            as tester_emails,   -- e.g. array['a@gmail.com','b@gmail.com']
    date '2026-12-03'          as test_start,
    'Asia/Dhaka'               as tz
),
cohort as (
  select u.id as user_id,
         left(u.email, 3) || '***' || right(u.email, 10) as email_masked,
         p.display_name,
         u.created_at as signed_up_at,
         u.last_sign_in_at
  from auth.users u
  left join public.profiles p on p.id = u.id
  cross join params
  where (cardinality(params.tester_emails) = 0
         or lower(u.email) = any (params.tester_emails))
    and not exists (select 1 from public.user_roles r
                    where r.user_id = u.id and r.role::text in ('super_admin','raqi'))
),
-- Every interaction we can attribute to a user, with its timestamp.
events as (
  select c.user_id, tc.occurred_at as at, 'care_task'::text as kind
  from public.task_completions tc
  join public.patients pt on pt.id = tc.patient_id
  join cohort c on c.user_id = pt.user_id
  union all
  select pr.owner_user_id, pr.occurred_at, 'routine'
  from public.personal_routine_progress pr
  join cohort c on c.user_id = pr.owner_user_id
  union all
  select nd.user_id, nd.last_seen_at, 'app_open'
  from public.notification_devices nd
  join cohort c on c.user_id = nd.user_id
),
per_user as (
  select
    c.user_id,
    count(*) filter (where e.kind = 'care_task')                       as care_actions,
    count(*) filter (where e.kind = 'routine')                         as routine_actions,
    count(distinct (e.at at time zone (select tz from params))::date)
      filter (where e.at >= (select test_start from params))           as active_days,
    max(e.at)                                                          as last_activity
  from cohort c
  left join events e on e.user_id = c.user_id
  group by c.user_id
),
care as (
  select pt.user_id,
         count(*) filter (where ti.scheduled_at >= (select test_start from params)
                          and ti.scheduled_at < now())                 as due,
         count(*) filter (where ti.status = 'completed'
                          and ti.scheduled_at >= (select test_start from params)) as completed,
         count(*) filter (where ti.status = 'skipped'
                          and ti.scheduled_at >= (select test_start from params)) as skipped,
         count(*) filter (where ti.status = 'missed'
                          and ti.scheduled_at >= (select test_start from params)) as missed
  from public.task_instances ti
  join public.patients pt on pt.id = ti.patient_id
  group by pt.user_id
)
-- ===== REPORT A: per tester ==========================================
select
  c.display_name,
  c.email_masked,
  c.signed_up_at::date                                   as signed_up,
  c.last_sign_in_at                                      as last_sign_in,
  pu.last_activity,
  pu.active_days                                         as active_days_since_start,
  (select (current_date - test_start) + 1 from params)   as days_elapsed,
  coalesce(ca.due, 0)       as care_tasks_due,
  coalesce(ca.completed, 0) as care_completed,
  coalesce(ca.skipped, 0)   as care_skipped,
  coalesce(ca.missed, 0)    as care_missed,
  case when coalesce(ca.due,0) > 0
       then round(100.0 * ca.completed / ca.due, 1) end  as care_completion_pct,
  pu.routine_actions                                     as routine_marks_total
from cohort c
join per_user pu on pu.user_id = c.user_id
left join care ca on ca.user_id = c.user_id
order by pu.active_days desc nulls last, pu.last_activity desc nulls last;

-- ===== REPORT B: daily active testers (copy as a separate query) ======
-- Uncomment, or run on its own:
-- with params as (select date '2026-12-03' as test_start, 'Asia/Dhaka' as tz)
-- select d::date as day,
--   count(distinct x.user_id) as active_testers
-- from params, generate_series(test_start, current_date, interval '1 day') d
-- left join (
--   select pt.user_id, tc.occurred_at as at from public.task_completions tc
--     join public.patients pt on pt.id = tc.patient_id
--   union all select owner_user_id, occurred_at from public.personal_routine_progress
--   union all select user_id, last_seen_at from public.notification_devices
-- ) x on (x.at at time zone params.tz)::date = d::date
-- group by 1 order by 1;
