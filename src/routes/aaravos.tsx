import { createFileRoute } from "@tanstack/react-router";
import { Lock, RefreshCw } from "lucide-react";
import { useEffect, useState, type FormEvent } from "react";

import { BTN_PRIMARY, BTN_SECONDARY, CARD, Eyebrow, Logo } from "@/components/site/ui";
import { getAdminStats, type AdminResult, type AdminStats, type Window } from "@/lib/admin";

/** Private analytics. Not linked anywhere, noindex, and disallowed in robots.txt. */
export const Route = createFileRoute("/aaravos")({
  head: () => ({
    meta: [{ title: "Desk admin" }, { name: "robots", content: "noindex, nofollow" }],
  }),
  component: Admin,
});

const PIN_KEY = "desk-admin-pin";

const ERRORS: Record<Exclude<AdminResult, { ok: true }>["error"], string> = {
  bad_pin: "That PIN isn't right.",
  locked: "Too many wrong PINs today. Try again tomorrow (UTC).",
  not_configured:
    "Admin isn't set up yet: add the secrets AARAVOS_PIN and DESK_SUPABASE_SERVICE_ROLE_KEY in Lovable › Secrets.",
  db_error: "Couldn't read the database.",
};

function Admin() {
  const [pin, setPin] = useState("");
  const [stats, setStats] = useState<AdminStats | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function load(p: string) {
    setBusy(true);
    setError(null);
    try {
      const r = await getAdminStats({ data: { pin: p } });
      if (r.ok) {
        setStats(r.stats);
        sessionStorage.setItem(PIN_KEY, p);
      } else {
        setError(ERRORS[r.error] + (r.detail ? ` (${r.detail})` : ""));
        if (r.error === "bad_pin") sessionStorage.removeItem(PIN_KEY);
      }
    } catch {
      setError("Something went wrong. Try again.");
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => {
    const saved = sessionStorage.getItem(PIN_KEY);
    if (saved) {
      setPin(saved);
      void load(saved);
    }
  }, []);

  function submit(e: FormEvent) {
    e.preventDefault();
    if (pin) void load(pin);
  }

  if (!stats) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-g-bg px-5 text-g-text">
        <form onSubmit={submit} className={`${CARD} w-full max-w-sm p-7`}>
          <div className="flex items-center gap-2.5">
            <Logo className="h-7 w-7" />
            <span className="font-medium">Desk admin</span>
          </div>
          <label htmlFor="pin" className="mt-6 block font-mono text-[12px] text-g-ter">
            PIN
          </label>
          <input
            id="pin"
            type="password"
            inputMode="numeric"
            autoComplete="current-password"
            autoFocus
            value={pin}
            onChange={(e) => setPin(e.target.value)}
            className="mt-2 h-12 w-full rounded-xl border border-white/10 bg-g-raised px-4 font-mono text-[18px] tracking-[0.3em] text-g-text outline-none focus:border-white/30"
          />
          {error && (
            <p role="alert" className="mt-3 text-[13.5px] text-destructive">
              {error}
            </p>
          )}
          <button
            type="submit"
            disabled={busy || !pin}
            className={`${BTN_PRIMARY} mt-5 h-12 w-full`}
          >
            <Lock className="h-4 w-4" aria-hidden /> {busy ? "Checking…" : "Unlock"}
          </button>
        </form>
      </div>
    );
  }

  return <Dashboard stats={stats} busy={busy} error={error} onRefresh={() => load(pin)} />;
}

/* ---------- dashboard ---------- */

const fmt = (n: number) => n.toLocaleString("en-US");

function Tile({ label, value, sub }: { label: string; value: number | string; sub?: string }) {
  return (
    <div className={`${CARD} p-5`}>
      <p className="font-mono text-[11.5px] uppercase tracking-[0.08em] text-g-ter">{label}</p>
      <p className="mt-2 text-[32px] font-light leading-none tracking-[-0.03em] tabular-nums">
        {typeof value === "number" ? fmt(value) : value}
      </p>
      {sub && <p className="mt-2 text-[12.5px] text-g-sub">{sub}</p>}
    </div>
  );
}

const windowSub = (w: Window) => `today ${fmt(w.today)} · 7 days ${fmt(w.d7)}`;

/** Single-series 30-day bar chart with a hover tooltip and a table view. */
function DayBars({
  title,
  days,
  values,
  unit,
}: {
  title: string;
  days: string[];
  values: number[];
  unit: string;
}) {
  const [hover, setHover] = useState<number | null>(null);
  const [table, setTable] = useState(false);
  const max = Math.max(1, ...values);
  const total = values.reduce((a, b) => a + b, 0);
  const shown = hover ?? values.length - 1;
  return (
    <div className={`${CARD} p-5`}>
      <div className="flex items-start justify-between gap-3">
        <div>
          <p className="text-[14.5px] text-g-text">{title}</p>
          <p className="mt-1 font-mono text-[12px] text-g-ter">
            {fmt(total)} {unit} · last 30 days
          </p>
        </div>
        <button
          onClick={() => setTable(!table)}
          className="min-h-9 rounded-full border border-white/10 px-3 font-mono text-[11.5px] text-g-sub hover:text-g-text"
        >
          {table ? "Chart" : "Table"}
        </button>
      </div>
      {table ? (
        <div className="mt-4 max-h-48 overflow-y-auto font-mono text-[12px]">
          <table className="w-full">
            <thead className="text-g-ter">
              <tr>
                <th className="py-1 text-left font-normal">Day</th>
                <th className="py-1 text-right font-normal">{unit}</th>
              </tr>
            </thead>
            <tbody>
              {days.map((d, i) => (
                <tr key={d} className="border-t border-white/[0.05]">
                  <td className="py-1 text-g-sub">{d}</td>
                  <td className="py-1 text-right tabular-nums text-g-text">
                    {fmt(values[i] ?? 0)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <>
          <p className="mt-4 h-5 font-mono text-[12px] text-g-sub" aria-live="polite">
            {days[shown]}: <span className="text-g-text">{fmt(values[shown] ?? 0)}</span> {unit}
          </p>
          <div
            className="mt-2 flex h-28 items-end gap-[2px] border-b border-white/[0.12]"
            role="img"
            aria-label={`${title}: ${fmt(total)} ${unit} in the last 30 days`}
            onMouseLeave={() => setHover(null)}
          >
            {values.map((v, i) => (
              <div
                key={days[i]}
                className="flex h-full flex-1 items-end"
                onMouseEnter={() => setHover(i)}
                onTouchStart={() => setHover(i)}
              >
                <div
                  className={`w-full rounded-t-[4px] ${hover === i ? "bg-g-text" : "bg-g-blue"}`}
                  style={{ height: v ? `${Math.max(3, (v / max) * 100)}%` : "0" }}
                />
              </div>
            ))}
          </div>
          <div className="mt-1.5 flex justify-between font-mono text-[11px] text-g-ter">
            <span>{days[0]?.slice(5)}</span>
            <span>{days[days.length - 1]?.slice(5)}</span>
          </div>
        </>
      )}
    </div>
  );
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="mt-10">
      <Eyebrow>{title}</Eyebrow>
      <div className="mt-4">{children}</div>
    </section>
  );
}

function Dashboard({
  stats: s,
  busy,
  error,
  onRefresh,
}: {
  stats: AdminStats;
  busy: boolean;
  error: string | null;
  onRefresh: () => void;
}) {
  const series = (k: "remote" | "emma" | "voice" | "autopilot") => s.featureSeries.map((d) => d[k]);
  return (
    <div className="min-h-screen bg-g-bg text-g-text antialiased">
      <header className="sticky top-0 z-30 border-b border-white/[0.06] bg-g-bg/80 backdrop-blur-xl">
        <div className="mx-auto flex h-16 max-w-6xl items-center justify-between px-5">
          <div className="flex items-center gap-2.5">
            <Logo />
            <span className="font-medium">Desk admin</span>
          </div>
          <div className="flex items-center gap-3">
            <span className="hidden font-mono text-[12px] text-g-ter sm:inline">
              {new Date(s.generatedAt).toLocaleString()}
            </span>
            <button onClick={onRefresh} disabled={busy} className={BTN_SECONDARY}>
              <RefreshCw className={`h-4 w-4 ${busy ? "animate-spin" : ""}`} aria-hidden /> Refresh
            </button>
          </div>
        </div>
      </header>
      <main className="mx-auto max-w-6xl px-5 pb-20 pt-6">
        {error && (
          <p role="alert" className="text-[13.5px] text-destructive">
            {error}
          </p>
        )}

        <Section title="Downloads from the website">
          <div className="grid gap-3 sm:grid-cols-2">
            <Tile
              label="Desk for Mac (.dmg)"
              value={s.downloads.mac.d30}
              sub={`30 days · ${windowSub(s.downloads.mac)}`}
            />
            <Tile
              label="iPhone .ipa"
              value={s.downloads.iphone.d30}
              sub={`30 days · ${windowSub(s.downloads.iphone)}`}
            />
          </div>
          <div className="mt-3 grid gap-3 lg:grid-cols-2">
            <DayBars
              title="Mac downloads"
              unit="downloads"
              days={s.days}
              values={s.downloads.series.map((d) => d.mac)}
            />
            <DayBars
              title=".ipa downloads"
              unit="downloads"
              days={s.days}
              values={s.downloads.series.map((d) => d.iphone)}
            />
          </div>
          <p className="mt-3 text-[12.5px] text-g-ter">
            Counted when someone clicks a download button on the site (from the day this tracking
            went live). iPhone installs done by Desk for Mac aren't website downloads.
          </p>
        </Section>

        <Section title="Macs (Desk for Mac installs)">
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <Tile
              label="Macs registered"
              value={s.macs.total}
              sub={`${fmt(s.macs.new30)} new in 30 days`}
            />
            <Tile label="Online now" value={s.macs.online} sub="checked in within 25 min" />
            <Tile label="Active 24 h" value={s.macs.active1} />
            <Tile label="Active 7 days" value={s.macs.active7} />
          </div>
          <div className="mt-3 grid gap-3 lg:grid-cols-2">
            <DayBars title="New Macs" unit="Macs" days={s.days} values={s.macs.series} />
            <div className={`${CARD} p-5`}>
              <p className="text-[14.5px]">App versions</p>
              <ul className="mt-3 divide-y divide-white/[0.05] font-mono text-[12.5px]">
                {s.macs.versions.map((v) => (
                  <li key={v.version} className="flex justify-between py-2">
                    <span className="text-g-sub">{v.version}</span>
                    <span className="tabular-nums">{fmt(v.count)}</span>
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </Section>

        <Section title="Accounts & devices">
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <Tile
              label="Accounts"
              value={s.accounts.total}
              sub={`${fmt(s.accounts.new7)} new in 7 days · ${fmt(s.accounts.new30)} in 30`}
            />
            <Tile
              label="Signed-in devices"
              value={s.devices.total}
              sub={`${fmt(s.devices.new30)} new in 30 days`}
            />
            <Tile
              label="Devices active 24 h"
              value={s.devices.active1}
              sub={`${fmt(s.devices.active7)} in 7 days`}
            />
            <Tile
              label="Device types"
              value={Object.values(s.devices.kinds).reduce((a, b) => a + b, 0)}
              sub={Object.entries(s.devices.kinds)
                .filter(([, n]) => n)
                .map(([k, n]) => `${k} ${n}`)
                .join(" · ")}
            />
          </div>
          <div className="mt-3">
            <DayBars
              title="New accounts"
              unit="accounts"
              days={s.days}
              values={s.accounts.series}
            />
          </div>
        </Section>

        <Section title="Money">
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <Tile
              label="Paying subscriptions"
              value={s.accounts.activeSubs}
              sub={`${fmt(s.accounts.monthly)} monthly · ${fmt(s.accounts.yearly)} yearly (incl. trials)`}
            />
            <Tile
              label="In free trial"
              value={s.accounts.trialing}
              sub={`${fmt(s.accounts.trialsStarted)} trials ever started`}
            />
            <Tile
              label="24-hour passes"
              value={s.accounts.passesBought30}
              sub={`30 days · ${fmt(s.accounts.passesBoughtAll)} all time · ${fmt(s.accounts.passesActive)} active now`}
            />
            <Tile
              label="Saved cards"
              value={s.accounts.savedCards}
              sub={`${fmt(s.accounts.autoPass)} with auto pass · ${fmt(s.accounts.pastDue)} past due`}
            />
          </div>
        </Section>

        <Section title="Feature usage">
          <div className={`${CARD} overflow-x-auto`}>
            <table className="w-full min-w-[560px] text-left text-[14px]">
              <thead>
                <tr className="border-b border-white/[0.07] font-mono text-[11.5px] uppercase tracking-[0.08em] text-g-ter">
                  <th className="p-4 font-normal">Feature</th>
                  <th className="p-4 text-right font-normal">Today</th>
                  <th className="p-4 text-right font-normal">7 days</th>
                  <th className="p-4 text-right font-normal">30 days</th>
                  <th className="p-4 text-right font-normal">Users / devices (30 d)</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-white/[0.05] tabular-nums">
                {s.features.map((f) => (
                  <tr key={f.key}>
                    <th scope="row" className="p-4 font-normal">
                      {f.label} <span className="font-mono text-[11.5px] text-g-ter">{f.unit}</span>
                    </th>
                    <td className="p-4 text-right">{fmt(f.today)}</td>
                    <td className="p-4 text-right">{fmt(f.d7)}</td>
                    <td className="p-4 text-right">{fmt(f.d30)}</td>
                    <td className="p-4 text-right text-g-sub">{fmt(f.users30)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <div className="mt-3 grid gap-3 lg:grid-cols-2">
            <DayBars
              title="Remote control (free plan)"
              unit="minutes"
              days={s.days}
              values={series("remote")}
            />
            <DayBars title="Emma" unit="requests" days={s.days} values={series("emma")} />
            <DayBars
              title="Voice commands"
              unit="commands"
              days={s.days}
              values={series("voice")}
            />
            <DayBars title="Autopilot" unit="steps" days={s.days} values={series("autopilot")} />
          </div>
          <p className="mt-3 text-[12.5px] text-g-ter">
            Remote minutes are only counted for free-plan sessions (paid sessions aren't metered).
            Emma counts every request including spoken replies; voice and Autopilot count per
            device. Test devices are left out. Days are UTC.
          </p>
        </Section>

        <p className="mt-12 text-[12.5px] text-g-ter">
          Website visitors and page views are in Simple Analytics and Lovable's analytics.
        </p>
      </main>
    </div>
  );
}
