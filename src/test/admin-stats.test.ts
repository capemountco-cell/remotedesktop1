import { afterEach, describe, expect, it, vi } from "vitest";

import { buildStats } from "@/lib/admin";
import { findLiveGuide, GUIDES, liveGuides } from "@/content/guides";

const today = new Date().toISOString().slice(0, 10);
const hoursAgo = (h: number) => new Date(Date.now() - h * 3_600_000).toISOString();

const TABLES: Record<string, unknown[]> = {
  desk_ai_usage: [
    { device_id: "site_dl:mac", day: today, requests: 4 },
    { device_id: "site_dl:iphone", day: today, requests: 1 },
    { device_id: "free_remote:acct-1", day: today, requests: 12 },
    { device_id: "free_ai:acct-1", day: today, requests: 3 },
    { device_id: "D58413B1-679F-4DBB-B164-3718E3A18DED", day: today, requests: 7 },
    { device_id: "voice:D58413B1", day: today, requests: 2 },
    { device_id: "autopilot:D58413B1", day: today, requests: 9 },
    { device_id: "claude-test-device-0001", day: today, requests: 50 },
    { device_id: "admin_pin_fail", day: today, requests: 2 },
  ],
  desk_accounts: [
    {
      created_at: hoursAgo(2),
      plan: "annual",
      sub_status: "trialing",
      sub_period_end: null,
      pass_expires_at: null,
      trial_used: true,
      auto_pass: false,
      card_last4: "4242",
    },
    {
      created_at: hoursAgo(24 * 20),
      plan: null,
      sub_status: null,
      sub_period_end: null,
      pass_expires_at: hoursAgo(-5),
      trial_used: false,
      auto_pass: true,
      card_last4: null,
    },
  ],
  desk_account_tokens: [
    { device_name: "Sam's iPhone", created_at: hoursAgo(3), last_used_at: hoursAgo(1) },
    { device_name: "iPad", created_at: hoursAgo(24 * 40), last_used_at: hoursAgo(24 * 10) },
  ],
  desk_hosts: [
    { app_version: "1.4", created_at: hoursAgo(5), updated_at: hoursAgo(0.1) },
    { app_version: "1.3", created_at: hoursAgo(24 * 45), updated_at: hoursAgo(24 * 3) },
  ],
  desk_pass_credits: [{ credited_at: hoursAgo(30) }],
};

afterEach(() => vi.unstubAllGlobals());

describe("admin stats", () => {
  it("aggregates downloads, Macs, accounts and features, leaving out test devices", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string) => {
        const table = new URL(url).pathname.split("/").pop() ?? "";
        return new Response(JSON.stringify(TABLES[table] ?? []), { status: 200 });
      }),
    );
    const s = await buildStats();
    expect(s.days).toHaveLength(30);
    expect(s.downloads.mac).toEqual({ today: 4, d7: 4, d30: 4 });
    expect(s.downloads.iphone.d30).toBe(1);
    expect(s.macs).toMatchObject({ total: 2, online: 1, active1: 1, active7: 2, new30: 1 });
    expect(s.accounts).toMatchObject({
      total: 2,
      new7: 1,
      trialing: 1,
      yearly: 1,
      passesActive: 1,
      passesBoughtAll: 1,
      savedCards: 1,
      autoPass: 1,
    });
    expect(s.devices.kinds).toMatchObject({ iPhone: 1, iPad: 1 });
    const f = Object.fromEntries(s.features.map((x) => [x.key, x.d30]));
    expect(f).toMatchObject({ remote: 12, emma_free: 3, emma: 7, voice: 2, autopilot: 9 });
  });
});

describe("scheduled guides", () => {
  it("hides guides until their publish day", () => {
    const future = GUIDES.find((g) => g.published > "2026-12-19");
    expect(future).toBeDefined();
    expect(findLiveGuide(future!.slug, "2026-12-19")).toBeUndefined();
    expect(findLiveGuide(future!.slug, future!.published)).toBeDefined();
    expect(liveGuides("2026-12-19").every((g) => g.published <= "2026-12-19")).toBe(true);
  });
});
