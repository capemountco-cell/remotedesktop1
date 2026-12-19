/**
 * Server-only access to Desk's database (the "fillsign" Supabase project that the Desk API uses).
 * Needs the secret DESK_SUPABASE_SERVICE_ROLE_KEY (add it in Lovable › Secrets). Never import this
 * from browser code.
 */
export const DESK_SUPABASE_URL = "https://qxicmbqqyedtggaowvrr.supabase.co";

export function serviceKey() {
  return process.env["DESK_SUPABASE_SERVICE_ROLE_KEY"] ?? "";
}

export async function deskRest<T = unknown>(path: string): Promise<T> {
  const key = serviceKey();
  const r = await fetch(`${DESK_SUPABASE_URL}/rest/v1/${path}`, {
    headers: { apikey: key, Authorization: `Bearer ${key}` },
  });
  if (!r.ok) throw new Error(`db ${path.split("?")[0]} ${r.status}`);
  return (await r.json()) as T;
}

/** Adds n to today's counter `key` in desk_ai_usage (the same counter table the Desk API uses). */
export async function deskCount(key: string, n = 1): Promise<number | null> {
  const k = serviceKey();
  if (!k) return null;
  const r = await fetch(`${DESK_SUPABASE_URL}/rest/v1/rpc/desk_usage_add`, {
    method: "POST",
    headers: { apikey: k, Authorization: `Bearer ${k}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_key: key, p_n: n }),
  });
  return r.ok ? Number(await r.json()) : null;
}
