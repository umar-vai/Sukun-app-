# SukunLife and CRM integration: start here

For the CRM developer. Read in this order. Everything is JSON over HTTPS, signed with HMAC.

| # | File | What it is |
| --- | --- | --- |
| 1 | `README_CRM_START_HERE.md` | This page: order, environments, first steps |
| 2 | `API_CONTRACT.md` | v1 routes that exist today: templates, patient provisioning, prescriptions, progress, the signing scheme with a .NET example |
| 3 | `API_CONTRACT_V2_BOOKING_REFERRAL.md` | v2: appointment booking (what we need from your API, N1 to N9), template management from the CRM (decided), resource list, referral (later) |
| 4 | `CRM_DEVELOPER_HANDOFF.md` | Short checklist of what to build on the CRM side |
| 5 | `schemas/*.json` | JSON Schema (draft 2020-12) for every request and event. `required` lists the mandatory fields; everything else is optional |
| 6 | `fixtures/*.json` | A valid example for every schema |
| 7 | `postman/SukunLife_CRM_Integration.postman_collection.json` | Ready requests; the folder script signs them for you |

## Schemas at a glance

| Schema | Direction | Route | Status |
| --- | --- | --- | --- |
| `template_catalog.v1` | app to CRM | `GET /templates` | live on staging |
| `provision_request.v1` / `provision_response.v1` | CRM to app | `POST /patients/provision` | live on staging |
| `link_request.v1` | CRM to app | `POST /patients/link` | live on staging |
| `prescription_event.v1` | CRM to app | `POST /prescriptions` | live on staging |
| `progress_summary.v1` | app to CRM (pull) | `GET /progress` | live on staging |
| `progress_event.v1` | app to CRM (push to your webhook) | your URL | needs your webhook URL |
| `template_upsert.v1` / `template_upsert_response.v1` | CRM to app | `PUT /templates/{id}` | live on staging (v1.1) |
| `resources_list.v1` | app to CRM | `GET /resources` | live on staging (v1.1) |
| `booking_request.v1` | app to CRM | your appointment API | proposed, needs your API |
| `booking_event.v1` | CRM to app | `POST /bookings/events` | proposed, not built yet |
| `referral_event.v1` | CRM to app | `POST /referrals/events` | later, rules not decided |

## Environments

| | Staging (use this now) | Production |
| --- | --- | --- |
| Base URL | `https://qacklgqvxvjjzsimjoip.supabase.co/functions/v1/crm-integration` | given later, after staging sign-off |
| Key id | `crm-stg-1` | a different key |
| Secret | sent to you separately by the SukunLife owner, never in this package | a different secret |

Staging holds test data only. Never send real patients to staging.

## First hour

1. Import the Postman collection. Create your own environment and set `sukun_key_id` and
   `sukun_hmac_secret` as CURRENT values (not initial or shared values).
2. Run `GET templates`. You should get 51 templates with `template_id`, `template_revision` and
   `parameters`. This is the one-time seed for your template table.
3. Run `POST patients/provision` with a test patient (made up name, a test phone number). You get a
   patient ID and a temporary password once. Do not log them.
4. Run `POST prescriptions (issue)` using that `crm_patient_id`. The test patient's amal is now
   live in the app.
5. Implement the same signing in your backend (`API_CONTRACT.md`, .NET example), then call the same
   routes from your code.

A `401 {"code":"unauthorized"}` always means the signature, key id or clock (5 minute window) is
wrong; the server never says which, on purpose. Check that you sign the path starting at
`/crm-integration/...` and the exact body bytes you send.

## What we need back from you

The answers to N1 to N9 (`API_CONTRACT_V2_BOOKING_REFERRAL.md` section 3.1), your staging base URL,
your progress webhook URL with a key id and secret for it, and the date your CRM moves to its new
server with its final domain.
