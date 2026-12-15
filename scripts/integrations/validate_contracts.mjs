#!/usr/bin/env node
// Contract tests: every fixture must satisfy its JSON Schema and every
// "bad" case must be rejected. Run: cd scripts/integrations && npm i && npm run validate
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";

const root = join(dirname(fileURLToPath(import.meta.url)), "../../docs/integrations");
const load = (p) => JSON.parse(readFileSync(join(root, p), "utf8"));
const ajv = new Ajv2020({ allErrors: true, strict: true, strictRequired: false });
addFormats(ajv);

const schemas = {};
for (const f of readdirSync(join(root, "schemas"))) {
  schemas[f.split(".")[0]] = ajv.compile(load(`schemas/${f}`));
}

let failures = 0;
const check = (name, ok) => {
  console.log(`${ok ? "ok  " : "FAIL"} ${name}`);
  if (!ok) failures += 1;
};
const valid = (schema, doc, name) => {
  const ok = schemas[schema](doc);
  check(name, ok);
  if (!ok) console.log(JSON.stringify(schemas[schema].errors, null, 2));
};
const invalid = (schema, doc, name) => check(`rejects: ${name}`, !schemas[schema](doc));

for (const f of ["prescription_issued", "prescription_updated", "prescription_cancelled"]) {
  valid("prescription_event", load(`fixtures/${f}.json`), `fixture ${f}`);
}
valid("progress_event", load("fixtures/progress_event.json"), "fixture progress_event");
valid("progress_summary", load("fixtures/progress_summary.json"), "fixture progress_summary");
valid("template_catalog", load("fixtures/template_catalog.sample.json"), "fixture template_catalog.sample");

const issued = load("fixtures/prescription_issued.json");
const clone = () => structuredClone(issued);
let bad;
bad = clone(); bad.items[0].frequency = undefined; invalid("prescription_event", bad, "item without frequency");
bad = clone(); delete bad.items[0].reminder_times; invalid("prescription_event", bad, "item without reminder_times");
bad = clone(); bad.items = []; invalid("prescription_event", bad, "issued event with no items");
bad = clone(); bad.prescription.staff_only_note = "x"; invalid("prescription_event", bad, "staff-only note field");
bad = clone(); bad.prescription.version = 0; invalid("prescription_event", bad, "version 0");
bad = clone(); bad.patient.password = "secret"; invalid("prescription_event", bad, "a password field");
bad = clone(); bad.items[0].reminder_times = ["7am"]; invalid("prescription_event", bad, "bad time format");
bad = clone(); bad.items[0].count = 0; invalid("prescription_event", bad, "count 0");
bad = clone(); bad.event_type = "prescription.draft"; invalid("prescription_event", bad, "draft events");
bad = clone(); delete bad.prescription.start_date; invalid("prescription_event", bad, "issued without start_date");

const catalog = load("fixtures/template_catalog.sample.json");
check("catalog has the official templates", catalog.templates.length === catalog.total_templates && catalog.total_templates >= 51);
check("template ids are unique", new Set(catalog.templates.map((t) => t.template_id)).size === catalog.templates.length);
check("every template carries a revision hash", catalog.templates.every((t) => /^sha256:[0-9a-f]{64}$/.test(t.template_revision)));
check("placeholders declared as parameters",
  catalog.templates.every((t) => ["{বার}", "{দিন}", "{মিনিট}"].every((p) =>
    t.instruction.includes(p) === t.parameters.some((q) => q.placeholder === p))));

// v2 PROPOSED contracts: booking and referral (API_CONTRACT_V2_BOOKING_REFERRAL.md).
valid("booking_request", load("fixtures/booking_request.json"), "fixture booking_request");
valid("booking_event", load("fixtures/booking_event.json"), "fixture booking_event");
valid("referral_event", load("fixtures/referral_event.json"), "fixture referral_event");

const bookingRequest = load("fixtures/booking_request.json");
const bookingEvent = load("fixtures/booking_event.json");
const referralEvent = load("fixtures/referral_event.json");
bad = structuredClone(bookingRequest); bad.applicant.password = "x"; invalid("booking_request", bad, "booking with a password field");
bad = structuredClone(bookingRequest); bad.contact.phone = "01711000000"; invalid("booking_request", bad, "booking phone not E.164");
bad = structuredClone(bookingRequest); bad.consent.contact_allowed = false; invalid("booking_request", bad, "booking without contact consent");
bad = structuredClone(bookingRequest); delete bad.preference.window; invalid("booking_request", bad, "window preference without window");
bad = structuredClone(bookingRequest); bad.preference = { kind: "slot" }; invalid("booking_request", bad, "slot preference without slot id");
bad = structuredClone(bookingRequest); bad.referral.code = "suk-1"; invalid("booking_request", bad, "malformed referral code");
bad = structuredClone(bookingRequest); bad.prescription_text = "x"; invalid("booking_request", bad, "prescription text in a booking");
bad = structuredClone(bookingEvent); delete bad.scheduled_start; invalid("booking_event", bad, "confirmed booking without a time");
bad = structuredClone(bookingEvent); bad.sequence = 0; invalid("booking_event", bad, "booking event sequence 0");
bad = structuredClone(bookingEvent); bad.amount_bdt = 1500; invalid("booking_event", bad, "payment amount in a booking event");
bad = structuredClone(bookingEvent); bad.event_type = "booking.cancelled"; invalid("booking_event", bad, "cancelled booking without reason");
bad = structuredClone(referralEvent); delete bad.reward; invalid("referral_event", bad, "rewarded referral without reward");
bad = structuredClone(referralEvent); bad.event_type = "referral.reversed"; delete bad.reward; invalid("referral_event", bad, "reversed referral without reason");
bad = structuredClone(referralEvent); bad.referrer_phone = "+8801711000000"; invalid("referral_event", bad, "referrer phone in a referral event");

// Owner decision 2026-12-14: the CRM is the template master (PUT /templates/{id}).
const upsert = load("fixtures/template_upsert.json");
valid("template_upsert", upsert, "fixture template_upsert");
valid("template_upsert", { ...upsert, template_id: "crm-ruqyah-water-2" }, "CRM-created template id");
bad = structuredClone(upsert); bad.template_id = "new01"; invalid("template_upsert", bad, "template id outside both namespaces");
bad = structuredClone(upsert); bad.crm_revision = 0; invalid("template_upsert", bad, "template crm_revision 0");
bad = structuredClone(upsert); bad.parameters[0].placeholder = "{সময়}"; invalid("template_upsert", bad, "unknown placeholder");
bad = structuredClone(upsert); bad.resource_refs[0].kind = "url"; invalid("template_upsert", bad, "raw URL resource ref");
bad = structuredClone(upsert); bad.quran_text = "x"; invalid("template_upsert", bad, "Quran text inside a template");
bad = structuredClone(upsert); delete bad.updated_by; invalid("template_upsert", bad, "template change without the staff who made it");
const upsertAnswer = load("fixtures/template_upsert_response.json");
valid("template_upsert_response", upsertAnswer, "fixture template_upsert_response");
valid("template_upsert_response", { status: "stale", template_id: "a05", stored_crm_revision: 3, template_revision: upsertAnswer.template_revision }, "stale answer");
valid("template_upsert_response", { status: "rejected", code: "invalid_resource_ref", details: { refs: ["x"] } }, "rejected answer");
invalid("template_upsert_response", { status: "rejected", code: "quota" , details: {} }, "unknown rejection code");
const resources = load("fixtures/resources_list.json");
valid("resources_list", resources, "fixture resources_list");
bad = structuredClone(resources); bad.resources[0].body = "text"; invalid("resources_list", bad, "resource body text in the list");
bad = structuredClone(resources); bad.resources[1].ref = "quran:115"; invalid("resources_list", bad, "surah 115");
bad = structuredClone(resources); bad.resources[0].media_url = "https://x"; invalid("resources_list", bad, "media URL in the list");
{
  const rx = load("fixtures/prescription_issued.json");
  rx.items[0].template_id = "crm-ruqyah-water-2";
  valid("prescription_event", rx, "prescription with a CRM-created template id");
  rx.items[0].template_id = "crm-";
  invalid("prescription_event", rx, "empty CRM template id");
}

// v1 live routes documented as JSON: provision and link.
const prov = load("fixtures/provision_request.json");
valid("provision_request", prov, "fixture provision_request");
valid("provision_request", { request_id: prov.request_id, crm_patient_id: "X", full_name: "Y" }, "provision with only required fields");
valid("provision_response", load("fixtures/provision_response_issued.json"), "fixture provision_response_issued");
valid("provision_response", { patient_id: prov.request_id, created: false, patient_code: "SL-2026-AAAAAA", credentials: { status: "already_active" } }, "provision response already_active");
valid("link_request", load("fixtures/link_request.json"), "fixture link_request");
bad = structuredClone(prov); delete bad.request_id; invalid("provision_request", bad, "provision without request_id");
bad = structuredClone(prov); bad.password = "x"; invalid("provision_request", bad, "provision with a password");
bad = { ...load("fixtures/provision_response_issued.json") }; bad.credentials = { status: "already_active", temporary_password: "x" }; invalid("provision_response", bad, "password leaked with already_active");

if (failures) { console.error(`${failures} contract check(s) failed`); process.exit(1); }
console.log("all contract checks passed");
