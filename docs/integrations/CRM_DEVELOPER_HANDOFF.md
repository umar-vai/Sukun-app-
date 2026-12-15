# CRM developer handoff

December 2026 update: appointment booking from the app, the referral program, template proposals
and the Postman collection are in `API_CONTRACT_V2_BOOKING_REFERRAL.md` (PROPOSED) and
`postman/SukunLife_CRM_Integration.postman_collection.json`. Import the collection, set
`sukun_key_id` and `sukun_hmac_secret` as CURRENT values in your own environment only, and fill the
"CRM API" folder with your real appointment endpoints (checklist N1 to N9). The CRM prescription
must become template based (one item per `template_id`); free text is not parsed.

What you can build against today: everything in `API_CONTRACT.md`. It is verified on the
SukunLife side only; no CRM has called it yet.

1. Pull the catalog: `GET /templates`, store `template_id`, `template_revision`, `parameters`.
   Show raqis the placeholders as required inputs (count, days, minutes).
2. Owner decision 2026-12-14: after the one-time pull, the CRM is the template master. Save
   every template create or change with `PUT /templates/{template_id}` (live on staging since
   2026-12-15, see `API_CONTRACT_V2_BOOKING_REFERRAL.md` section 5) before any prescription uses
   it; it is live in the app at once. Pick duas, surahs and audio from `GET /resources`; never send
   their text. Staging is already switched to CRM master, so test it there freely. On Production
   the route answers `409 crm_not_master` until the owner's cutover date.
   Raqis must enter exact reminder times for every item.
3. When a patient is registered, call `POST /patients/provision`; show the returned ID and temporary
   password to staff once (never store or log them) so they can hand them to the patient. When a
   prescription is confirmed, call `POST /prescriptions`. (`POST /patients/link` maps an already existing
   SukunLife profile.) Always send explicit counts, frequency and reminder times.
4. Revisions use the same `crm_prescription_id` with a higher `version`. Cancel with
   `prescription.cancelled` and a higher version.
5. Expose a webhook that accepts `progress_event.v1`, verifies our signature (same algorithm,
   your secret), deduplicates on `event_id`, and answers 2xx. Or poll `GET /progress`.
6. Test against the fixtures in `docs/integrations/fixtures/`.

Needed from you: the webhook URL and a key id plus secret for it; the CRM ids you will use for
patient, customer and family; confirmation of the CRM customer to family relationship.
Needed from SukunLife before go-live: the CRM signing key and the staging URL.
