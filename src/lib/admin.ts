import { createServerFn } from "@tanstack/react-start";

import { deskCount, deskRest, serviceKey } from "./desk-db.server";

/**
 * /aaravos admin analytics. The PIN lives in the secret AARAVOS_PIN and the database key in
 * DESK_SUPABASE_SERVICE_ROLE_KEY (both in Lovable › Secrets). Nothing here reaches the browser
 * except the aggregated numbers: no emails, card details or device names.
 */

const MAX_FAILS_PER_DAY = 30;
const DAYS = 30;

export type Window = { today: number; d7: number; d30: number };
export type FeatureStat = Window & { key: string; label: string; unit: string; users30: number };
export type AdminStats = {
  generatedAt: string;
  days: string[];
  downloads: {
    mac: Window;
    iphone: Window;
    series: { day: string; mac: number; iphone: number }[];
  };
  accounts: {
    total: number;
    new7: number;
    new30: number;
    trialing: number;
    activeSubs: number;
    pastDue: number;
    monthly: number;
    yearly: number;
    passesActive: number;
    passesBought30: number;
    passesBoughtAll: number;
    savedCards: number;
    autoPass: number;
    trialsStarted: number;
    series: number[];
  };
  devices: {
    total: number;
    active1: number;
    active7: number;
    new30: number;
    kinds: Record<string, number>;
  };
  macs: {
    total: number;
    online: number;
    active1: number;
    active7: number;
    new30: number;
    versions: { version: string; count: number }[];
    series: number[];
  };
  features: FeatureStat[];
  featureSeries: { day: string; remote: number; emma: number; voice: number; autopilot: number }[];
};

export type AdminResult =
  | { ok: true; stats: AdminStats }
  | { ok: false; error: "bad_pin" | "locked" | "not_configured" | "db_error"; detail?: string };

async function sha256(s: string) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Constant-time comparison of two strings via their hashes. */
async function sameSecret(a: string, b: string) {
  const [x, y] = await Promise.all([sha256(a), sha256(b)]);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x.charCodeAt(i) ^ y.charCodeAt(i);
  return diff === 0;
}

const dayStr = (d: Date) => d.toISOString().slice(0, 10);
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

function lastDays(n: number) {
  const out: string[] = [];
  const now = new Date();
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - i));
    out.push(dayStr(d));
  }
  return out;
}

type UsageRow = { device_id: string; day: string; requests: number };

/** What each desk_ai_usage key prefix measures (see backend/functions/desk-api). */
function featureOf(key: string): string | null {
  if (/test/i.test(key)) return null;
  if (key.startsWith("site_dl:")) return null;
  if (key === "admin_pin_fail") return null;
  if (key.startsWith("free_remote:")) return "remote";
  if (key.startsWith("free_ai:")) return "emma_free";
  if (key.startsWith("voice:")) return "voice";
  if (key.startsWith("autopilot:")) return "autopilot";
  if (key.startsWith("link:")) return "link";
  if (!key.includes(":")) return "emma";
  return null;
}

const FEATURES: { key: string; label: string; unit: string }[] = [
  { key: "remote", label: "Remote control (free plan)", unit: "minutes" },
  { key: "emma", label: "Emma (all users, incl. spoken replies)", unit: "requests" },
  { key: "emma_free", label: "Emma messages (free plan)", unit: "messages" },
  { key: "voice", label: "Voice commands", unit: "commands" },
  { key: "autopilot", label: "Autopilot", unit: "steps" },
  { key: "link", label: "Add another device (code redeemed)", unit: "attempts" },
];

export async function buildStats(): Promise<AdminStats> {
  const days = lastDays(DAYS);
  const from = days[0] ?? dayStr(new Date());
  const today = days[days.length - 1] ?? dayStr(new Date());
  const d7 = days[days.length - 7] ?? from;
  const now = Date.now();
  const ago = (ms: number) => new Date(now - ms).toISOString();
  const H = 3_600_000;

  const [usage, accounts, tokens, hosts, passes] = await Promise.all([
    deskRest<UsageRow[]>(
      `desk_ai_usage?day=gte.${from}&select=device_id,day,requests&limit=100000`,
    ),
    deskRest<
      {
        created_at: string;
        plan: string | null;
        sub_status: string | null;
        sub_period_end: string | null;
        pass_expires_at: string | null;
        trial_used: boolean;
        auto_pass: boolean | null;
        card_last4: string | null;
      }[]
    >(
      "desk_accounts?select=created_at,plan,sub_status,sub_period_end,pass_expires_at,trial_used,auto_pass,card_last4&limit=100000",
    ),
    deskRest<{ device_name: string | null; created_at: string; last_used_at: string | null }[]>(
      "desk_account_tokens?select=device_name,created_at,last_used_at&limit=100000",
    ),
    deskRest<{ app_version: string | null; created_at: string; updated_at: string }[]>(
      "desk_hosts?select=app_version,created_at,updated_at&limit=100000",
    ),
    deskRest<{ credited_at: string }[]>("desk_pass_credits?select=credited_at&limit=100000"),
  ]);

  // ---- downloads (counted by /download/mac and /download/iphone) ----
  const dl = (kind: string) => {
    const rows = usage.filter((r) => r.device_id === `site_dl:${kind}`);
    const sum = (since: string) =>
      rows.filter((r) => r.day >= since).reduce((s, r) => s + r.requests, 0);
    return { today: sum(today), d7: sum(d7), d30: sum(from) };
  };
  const dlDay = (kind: string, day: string) =>
    usage.find((r) => r.device_id === `site_dl:${kind}` && r.day === day)?.requests ?? 0;

  // ---- feature usage ----
  const byFeature = new Map<string, UsageRow[]>();
  for (const r of usage) {
    const f = featureOf(r.device_id);
    if (!f) continue;
    const list = byFeature.get(f) ?? [];
    list.push(r);
    byFeature.set(f, list);
  }
  const features: FeatureStat[] = FEATURES.map((f) => {
    const rows = byFeature.get(f.key) ?? [];
    const sum = (since: string) =>
      rows.filter((r) => r.day >= since).reduce((s, r) => s + r.requests, 0);
    return {
      ...f,
      today: sum(today),
      d7: sum(d7),
      d30: sum(from),
      users30: new Set(rows.map((r) => r.device_id)).size,
    };
  });
  const featureDay = (key: string, day: string) =>
    (byFeature.get(key) ?? []).filter((r) => r.day === day).reduce((s, r) => s + r.requests, 0);

  // ---- accounts ----
  const isLive = (iso: string | null) => Boolean(iso && Date.parse(iso) > now);
  const subLive = accounts.filter((a) =>
    ["trialing", "active", "past_due"].includes(a.sub_status ?? ""),
  );
  const acctDay = (day: string) => accounts.filter((a) => a.created_at.slice(0, 10) === day).length;

  // ---- devices (iPhones/iPads signed in to an account) ----
  const kinds: Record<string, number> = { iPhone: 0, iPad: 0, Mac: 0, Other: 0 };
  for (const t of tokens) {
    const n = (t.device_name ?? "").toLowerCase();
    const k = n.includes("ipad")
      ? "iPad"
      : n.includes("iphone")
        ? "iPhone"
        : /mac/.test(n)
          ? "Mac"
          : "Other";
    kinds[k] = (kinds[k] ?? 0) + 1;
  }

  // ---- Macs (Desk for Mac re-registers every 10 minutes while running) ----
  const versions = new Map<string, number>();
  for (const h of hosts)
    versions.set(h.app_version ?? "unknown", (versions.get(h.app_version ?? "unknown") ?? 0) + 1);

  return {
    generatedAt: new Date().toISOString(),
    days,
    downloads: {
      mac: dl("mac"),
      iphone: dl("iphone"),
      series: days.map((day) => ({ day, mac: dlDay("mac", day), iphone: dlDay("iphone", day) })),
    },
    accounts: {
      total: accounts.length,
      new7: accounts.filter((a) => a.created_at >= ago(7 * 24 * H)).length,
      new30: accounts.filter((a) => a.created_at >= ago(30 * 24 * H)).length,
      trialing: subLive.filter((a) => a.sub_status === "trialing").length,
      activeSubs: subLive.filter((a) => a.sub_status === "active").length,
      pastDue: subLive.filter((a) => a.sub_status === "past_due").length,
      monthly: subLive.filter((a) => a.plan === "monthly").length,
      yearly: subLive.filter((a) => a.plan === "annual" || a.plan === "yearly").length,
      passesActive: accounts.filter((a) => isLive(a.pass_expires_at)).length,
      passesBought30: passes.filter((p) => p.credited_at >= ago(30 * 24 * H)).length,
      passesBoughtAll: passes.length,
      savedCards: accounts.filter((a) => a.card_last4).length,
      autoPass: accounts.filter((a) => a.auto_pass).length,
      trialsStarted: accounts.filter((a) => a.trial_used).length,
      series: days.map(acctDay),
    },
    devices: {
      total: tokens.length,
      active1: tokens.filter((t) => (t.last_used_at ?? "") >= ago(24 * H)).length,
      active7: tokens.filter((t) => (t.last_used_at ?? "") >= ago(7 * 24 * H)).length,
      new30: tokens.filter((t) => t.created_at >= ago(30 * 24 * H)).length,
      kinds,
    },
    macs: {
      total: hosts.length,
      online: hosts.filter((h) => h.updated_at >= ago(0.4 * H)).length,
      active1: hosts.filter((h) => h.updated_at >= ago(24 * H)).length,
      active7: hosts.filter((h) => h.updated_at >= ago(7 * 24 * H)).length,
      new30: hosts.filter((h) => h.created_at >= ago(30 * 24 * H)).length,
      versions: [...versions.entries()]
        .map(([version, count]) => ({ version, count }))
        .sort((a, b) => b.count - a.count),
      series: days.map((day) => hosts.filter((h) => h.created_at.slice(0, 10) === day).length),
    },
    features,
    featureSeries: days.map((day) => ({
      day,
      remote: featureDay("remote", day),
      emma: featureDay("emma", day),
      voice: featureDay("voice", day),
      autopilot: featureDay("autopilot", day),
    })),
  };
}

export const getAdminStats = createServerFn({ method: "POST" })
  .validator((d: unknown) => {
    const pin = typeof d === "object" && d && "pin" in d ? String((d as { pin: unknown }).pin) : "";
    return { pin: pin.slice(0, 64) };
  })
  .handler(async ({ data }): Promise<AdminResult> => {
    const expected = process.env["AARAVOS_PIN"] ?? "";
    if (!expected || !serviceKey()) return { ok: false, error: "not_configured" };

    // Global lockout after too many wrong PINs in a day (UTC), counted in the database.
    const today = dayStr(new Date());
    try {
      const fails = await deskRest<{ requests: number }[]>(
        `desk_ai_usage?device_id=eq.admin_pin_fail&day=eq.${today}&select=requests`,
      );
      if ((fails[0]?.requests ?? 0) >= MAX_FAILS_PER_DAY) return { ok: false, error: "locked" };
    } catch {
      return { ok: false, error: "db_error" };
    }

    if (!(await sameSecret(data.pin, expected))) {
      await Promise.all([deskCount("admin_pin_fail"), sleep(800)]);
      return { ok: false, error: "bad_pin" };
    }
    try {
      return { ok: true, stats: await buildStats() };
    } catch (e) {
      return { ok: false, error: "db_error", detail: String(e).slice(0, 120) };
    }
  });
