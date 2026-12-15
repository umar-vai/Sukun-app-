// CRM as template master (owner decision 2026-12-14): helpers for
// PUT /templates/{template_id} and GET /resources. Pure functions, tested in
// templates_test.ts. The database does the real validation.

export const TEMPLATE_ID = /^([a-z][0-9]{2}|crm-[a-z0-9][a-z0-9_-]{0,59})$/;

/** Template id from a route like /templates/crm-17, or null. */
export function templateIdFromRoute(route: string): string | null {
  const match = /^\/templates\/([^/]+)$/.exec(route);
  if (!match) return null;
  let id: string;
  try {
    id = decodeURIComponent(match[1]);
  } catch {
    return null;
  }
  return TEMPLATE_ID.test(id) ? id : null;
}

export type UpsertResult = {
  status: "applied" | "unchanged" | "stale" | "rejected";
  code?: string;
};

/** HTTP status for an integration_upsert_template result. */
export function statusForUpsert(result: UpsertResult): number {
  switch (result.status) {
    case "applied":
    case "unchanged":
      return 200;
    case "stale":
      return 409;
  }
  if (result.code === "crm_not_master") return 409;
  if (result.code === "category_mismatch") return 409;
  return 422;
}

/** Body must be an object whose template_id equals the id in the path. */
export function checkUpsertBody(
  body: unknown,
  pathId: string,
): { ok: true; body: Record<string, unknown> } | { ok: false; code: string } {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return { ok: false, code: "invalid_request" };
  }
  const record = body as Record<string, unknown>;
  if (record.template_id !== pathId) {
    return { ok: false, code: "template_id_mismatch" };
  }
  return { ok: true, body: record };
}

/** Weak validator for list query parameters shared by GET routes. */
export function parseListQuery(
  params: URLSearchParams,
  defaultLimit: number,
): { updatedSince: string | null; after: string | null; limit: number } | null {
  const updatedSince = params.get("updated_since");
  if (updatedSince && Number.isNaN(Date.parse(updatedSince))) return null;
  const rawLimit = params.get("limit");
  const limit = rawLimit === null ? defaultLimit : Number(rawLimit);
  if (!Number.isInteger(limit) || limit < 1 || limit > 500) return null;
  const after = params.get("after_id");
  if (after !== null && (after.length === 0 || after.length > 200)) return null;
  return { updatedSince, after, limit };
}
