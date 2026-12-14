# CRM and SukunLife API contract, v2 additions: booking, referral, template proposals

Date: 2026-12-14. Status: **PROPOSED**. Nothing in this file is implemented yet, except where a
section says "live". It extends `API_CONTRACT.md` (v1), which stays valid unchanged.
Owner-facing plan, risks and open decisions (Bangla): `CRM_BOOKING_REFERRAL_PLAN_2026_12.md`.

Source of truth is this Git folder. The Postman collection in `postman/` is a convenience copy.

## 0. Ground rules (agreed in the December meeting)

- Two separate databases. No side reads the other's tables. Only the HTTPS APIs below.
- Every server-to-server call is signed with the v1 HMAC scheme in `API_CONTRACT.md`
  (`X-Sukun-Key-Id`, `X-Sukun-Timestamp`, `X-Sukun-Request-Id`, `X-Sukun-Signature`).
  We ask the CRM to accept the same scheme on its own endpoints (we sign with a key the CRM gives
  us). If the CRM prefers another server-to-server scheme, say so before Friday 18 December.
- The Flutter app never calls the CRM directly and never holds a CRM key. It calls our Edge
  Function, which calls the CRM from the server.
- Every write carries an idempotency id. Repeating the same id with the same body is always safe.
- Times: ISO 8601 with offset (`2026-12-20T10:30:00+06:00`); dates `YYYY-MM-DD`; time zone
  `Asia/Dhaka` unless a field says otherwise. Text is UTF-8 (Bangla allowed in names and notes).
- Phone: Bangladesh mobile, sent as E.164 (`+8801XXXXXXXXX`).
- Unknown fields must be ignored by the receiver (forward compatible). Removing or renaming a
  field needs a new `schema_version`.

## 1. Identifier dictionary

The CRM developer asked for the "database structure". We do not share tables; these are the ids
and fields that cross the boundary.

| Field | Owner | Type | Meaning |
| --- | --- | --- | --- |
| `sukun_user_id` | SukunLife | uuid | One app login (Google member or patient login). Stable. |
| `sukun_patient_id` | SukunLife | uuid | One patient profile in the app. A family login may hold several. |
| `patient_code` | SukunLife | text | Human patient ID used to sign in. Shown to staff once at provisioning. |
| `crm_patient_id` | CRM | text, max 128 | CRM patient. Mapped 1 to 1 to `sukun_patient_id`. |
| `crm_customer_id` | CRM | text, max 128 | CRM paying customer (may differ from patient). |
| `crm_family_id` | CRM | text, max 128 | CRM family grouping. |
| `template_id` | SukunLife | text (`a01`, `b01`...) | One official amal template. |
| `template_revision` | SukunLife | `sha256:<hex>` | Exact content version of one template. |
| `crm_prescription_id` + `version` | CRM | text + int | One prescription and its revision number. |
| `sukun_booking_id` | SukunLife | uuid | A booking made in the app. Sent to the CRM with the booking. |
| `crm_booking_id` | CRM | text, max 128 | The CRM appointment created from it. |
| `crm_service_id` | CRM | text, max 128 | A bookable paid service. |
| `referral_code` | SukunLife | text, `^[A-Z0-9]{6,12}$` | One referrer's shareable code. |
| `referral_id` | SukunLife | uuid | One attribution (referrer to referred person). |

## 2. Live today (v1, see `API_CONTRACT.md`)

`GET /templates`, `POST /patients/provision`, `POST /patients/link`, `POST /prescriptions`,
`GET /progress`, progress webhook push. Base:
`https://<project-ref>.supabase.co/functions/v1/crm-integration`.
Database part is applied in Production; the Edge Function is not deployed yet. Staging first.

**Prescriptions must be structured.** The CRM's current prescription is free text. The app needs
one item per selected template with `template_id`, explicit `count` / `days` / `minutes` where the
template declares them, `frequency` and `reminder_times`. Free text is not parsed. The CRM can
still render its Bangla prescription page from the template `instruction` with placeholders
(`{বার}`, `{দিন}`, `{মিনিট}`) filled from the same values, so both sides show the same thing.

"বেলা" (morning, noon, afternoon, night) choices in the CRM UI must be turned into explicit
`HH:MM` reminder times before sending. Which times is an owner decision (D2 in the plan): either
the raqi enters them or an owner-approved fixed table is used on both sides. We never guess.

## 3. Appointment booking (phase 2, highest priority)

### 3.1 What we need from the CRM (please answer in your Postman folder)

The meeting agreed the CRM shares its existing appointment API, and we say what we need. This is
that list. Shapes below are a proposal; your actual endpoints and field names win, and our Edge
Function adapts to them.

| # | Need | Proposed endpoint (CRM side) |
| --- | --- | --- |
| N1 | List of services bookable from the app: id, Bangla name, short description, duration, price text (optional), online/office, active flag | `GET /services?bookable_in_app=true` |
| N2 | Available slots for a service and date range (or say if staff pick the time by phone) | `GET /services/{crm_service_id}/slots?from=&to=` |
| N3 | Create a booking request, idempotent on our `sukun_booking_id` | `POST /appointments` (body: `booking_request.v1`) |
| N4 | Read one booking's current status | `GET /appointments/{crm_booking_id}` |
| N5 | Cancel by the user (before confirmation, or with your cancellation rule) | `POST /appointments/{crm_booking_id}/cancel` |
| N6 | Push status changes to us | calls our `POST /bookings/events` (3.3) |
| N7 | Auth scheme, staging base URL, a stable HTTPS domain (the CRM server is moving) | n/a |
| N8 | Which fields sales staff must fill that a self-booking user cannot (we hide those) | n/a |
| N9 | Duplicate rule: what happens when the same phone already has an open booking | n/a |

Required behaviour for N3: the same `sukun_booking_id` sent twice returns the same
`crm_booking_id` and creates nothing new (we retry on timeouts). Answer `201` or `200` with
`{ "crm_booking_id": "...", "status": "requested" }`.

### 3.2 What we send (`booking_request.v1`)

Schema: `schemas/booking_request.v1.schema.json`. Example: `fixtures/booking_request.json`.
Contains the contact the user entered, the service, the preferred slot or time window, an
optional short note, an optional referral code, and the app identity (`sukun_user_id`, and
`sukun_patient_id` / `crm_patient_id` when the user is already a mapped patient) so the CRM can
attach the booking to an existing customer without matching by name. A consent timestamp records
that the user agreed to be contacted. No password, no prescription text.

### 3.3 CRM to SukunLife: `POST /bookings/events` (new route on `crm-integration`)

Body: `booking_event.v1` (`schemas/booking_event.v1.schema.json`, `fixtures/booking_event.json`).

| `event_type` | When |
| --- | --- |
| `booking.confirmed` | staff confirmed date and time |
| `booking.rescheduled` | date or time changed |
| `booking.cancelled` | cancelled by staff or customer (`reason_code`) |
| `booking.completed` | the session took place |
| `booking.no_show` | the customer did not come |

Rules: `event_id` unique per event (we deduplicate); `sequence` increases per booking, and an
event with a lower or equal `sequence` than the last applied one is answered `409 stale` and
ignored, so late deliveries never overwrite newer state. Answer codes: `200 applied`,
`200 replayed`, `404 booking_not_found` (a booking created in the CRM by staff that never came
from the app is simply not ours: do not send those), `409 stale`, `422 invalid_event`.
Payment amounts are not sent; only `payment_status` (`unpaid`, `paid`, `refunded`) because
referral rewards depend on it.

### 3.4 App internals (for reference, not a CRM concern)

Flutter calls our Edge Function `service-booking` with the user's Supabase session:
`GET /catalog` (cached copy of N1, N2), `POST /bookings`, `GET /bookings` (own only),
`POST /bookings/{id}/cancel`. The function stores the booking first (`service_bookings`, RLS: owner
reads own rows, writes only through the server), then calls N3. If the CRM is unreachable the
booking stays `pending_crm` and a scheduled retry sends it later; the user sees a calm
"request received" message, never a technical error. Limit: 3 open bookings per user per day.

## 4. Referral program (phase 4, waiting for business rules)

Business rules are NOT decided (plan, D6 and D7). Until they are, only the data flow is fixed.

- The app creates one `referral_code` per login and lets the user share it (link or text).
- A referred person enters the code when booking in the app. It travels in
  `booking_request.v1.referral.code`, already resolved by us to a `referral_id`.
- Walk-in or phone customers: staff type the code in the CRM, and the CRM checks it with
  `GET /referrals/codes/{code}` (new, HMAC). Answer: `{ "valid": true, "referral_code": "...",
  "referrer_display_name": "first name only" }` or `404`. No phone or email is returned.
- The CRM owns the money side (discount, credit, cash), because payments live there. It reports
  outcomes to `POST /referrals/events` (new, HMAC) with `referral_event.v1`
  (`schemas/referral_event.v1.schema.json`, `fixtures/referral_event.json`):
  `referral.qualified`, `referral.rewarded`, `referral.reversed` (refund or fraud),
  `referral.rejected` (self referral, duplicate person, expired).
- The app only displays status to the referrer. It never computes a reward amount.
- Single level only, unless the owner decides otherwise after legal advice.
- Fraud rules on our side: a login cannot use its own code; one attribution per referred
  person; the code is captured at the first booking only.

## 5. Template proposals from the CRM (only if the owner approves D1)

Default and current rule: SukunLife is the master of templates and the CRM mirrors them with
`GET /templates`. If the CRM needs a new amal, it sends a proposal instead of creating its own
template: `POST /templates/proposals` with title, instruction (placeholders allowed), category,
proposed parameters and the proposing staff id. A Super Admin reviews it in the app; on approval
it becomes an official template, gets a `template_id`, and reaches the CRM through the normal
catalog sync. Rejected proposals are reported back by status. The CRM never edits or deletes a
master template, so there is never a conflict about which copy is right.

## 6. Linking an app member to a CRM patient (phase 5, owner decision D3)

Today `POST /patients/provision` always creates a separate patient login. Proposed later: an
optional `sukun_booking_id` in the provision body. If that booking was made by a signed-in member,
the patient profile is attached to that member's login instead of creating a second one. The
booking id proves the link (the member created it in their own session); name or phone matching
is never used. Audited. Until the owner approves this, do not send the field.

## 7. Errors (all new routes)

Body is always `{ "code": "..." }` plus route specific ids. `401 unauthorized` for any signature
problem (no detail), `400 invalid_request`, `404 *_not_found`, `409 stale |
idempotency_conflict`, `422 invalid_event`, `500 internal_error`, `503 server_not_configured`.
On timeout or 5xx, retry the identical request (same ids, same body) with backoff.

## 8. Exchange checklist for Friday 18 December

From SukunLife to the CRM: this file, `API_CONTRACT.md`, `CRM_DEVELOPER_HANDOFF.md`, `schemas/`,
`fixtures/`, the Postman collection, the staging base URL and a staging key (secure channel, not
Postman, not chat).

From the CRM to SukunLife: answers to N1 to N9, the CRM Postman folder, staging base URL, the
progress webhook URL with its key id and secret (secure channel), the date the CRM moves to its
new server and the final domain.
