import test from "node:test";
import assert from "node:assert/strict";
import {
  checkUpsertBody,
  parseListQuery,
  statusForUpsert,
  templateIdFromRoute,
} from "./templates.ts";

test("template id is read from the route", () => {
  assert.deepEqual(templateIdFromRoute("/templates/a05"), "a05");
  assert.deepEqual(templateIdFromRoute("/templates/crm-17_b"), "crm-17_b");
  assert.deepEqual(templateIdFromRoute("/templates"), null);
  assert.deepEqual(templateIdFromRoute("/templates/A05"), null);
  assert.deepEqual(templateIdFromRoute("/templates/a05/x"), null);
  assert.deepEqual(templateIdFromRoute("/templates/%E0%A4"), null);
  assert.deepEqual(templateIdFromRoute("/templates/crm-"), null);
});

test("upsert results map to HTTP status", () => {
  assert.deepEqual(statusForUpsert({ status: "applied" }), 200);
  assert.deepEqual(statusForUpsert({ status: "unchanged" }), 200);
  assert.deepEqual(statusForUpsert({ status: "stale" }), 409);
  assert.deepEqual(
    statusForUpsert({ status: "rejected", code: "crm_not_master" }),
    409,
  );
  assert.deepEqual(
    statusForUpsert({ status: "rejected", code: "invalid_resource_ref" }),
    422,
  );
  assert.deepEqual(
    statusForUpsert({ status: "rejected", code: "invalid_parameters" }),
    422,
  );
});

test("body template_id must equal the path id", () => {
  assert.deepEqual(checkUpsertBody([], "a05"), {
    ok: false,
    code: "invalid_request",
  });
  assert.deepEqual(checkUpsertBody({ template_id: "a06" }, "a05"), {
    ok: false,
    code: "template_id_mismatch",
  });
  assert.deepEqual(checkUpsertBody({ template_id: "a05" }, "a05").ok, true);
});

test("list query is validated", () => {
  assert.deepEqual(parseListQuery(new URLSearchParams(""), 200), {
    updatedSince: null,
    after: null,
    limit: 200,
  });
  assert.deepEqual(parseListQuery(new URLSearchParams("limit=0"), 200), null);
  assert.deepEqual(parseListQuery(new URLSearchParams("limit=501"), 200), null);
  assert.deepEqual(parseListQuery(new URLSearchParams("limit=2.5"), 200), null);
  assert.deepEqual(
    parseListQuery(new URLSearchParams("updated_since=nope"), 200),
    null,
  );
  assert.deepEqual(
    parseListQuery(new URLSearchParams("after_id=quran:5&limit=50"), 200)
      ?.after,
    "quran:5",
  );
});
