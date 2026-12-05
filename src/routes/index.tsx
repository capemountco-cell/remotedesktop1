import { createFileRoute } from "@tanstack/react-router";
import { useState, type ReactNode } from "react";
import {
  Apple,
  ArrowDownToLine,
  Check,
  Globe,
  Keyboard,
  Laptop,
  Menu,
  MonitorSmartphone,
  Moon,
  ShieldCheck,
  Smartphone,
  X,
} from "lucide-react";

const DOWNLOADS =
  "https://qxicmbqqyedtggaowvrr.supabase.co/storage/v1/object/public/desk-downloads";
const IPA_URL = `${DOWNLOADS}/Desk.ipa`;
const DMG_URL = `${DOWNLOADS}/Desk.dmg`;

// Black Friday: 50% off subscriptions (not the 24-hour pass), applied automatically at checkout.
const PROMO = {
  label: "Black Friday",
  percent: 50,
  endsAt: new Date("2026-12-08T07:59:59Z"),
  endsText: "December 7",
};
const promoActive = () => Date.now() < PROMO.endsAt.getTime();
const sale = (cents: number) => Math.round((cents * (100 - PROMO.percent)) / 100);
const money = (cents: number) =>
  cents % 100 === 0
    ? `$${cents / 100}`
    : `$${Math.floor(cents / 100)}.${String(cents % 100).padStart(2, "0")}`;

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "Desk — Your Mac, in your hands" },
      {
        name: "description",
        content:
          "Desk turns your iPhone into a remote desktop for your Mac, with Emma: an AI Mac tech that diagnoses and fixes your Mac with you.",
      },
      { property: "og:title", content: "Desk — Your Mac, in your hands" },
      {
        property: "og:description",
        content:
          "Control your Mac from your iPhone. Trackpad, full keyboard, and an AI Mac tech built in.",
      },
    ],
  }),
  component: Index,
});

/* ---------- Graphite design primitives ---------- */

const CARD = "rounded-[18px] border border-white/[0.07] bg-g-card";
const H2 = "text-[34px] font-light leading-[1.08] tracking-[-0.035em] text-g-text sm:text-[46px]";
const BTN_PRIMARY =
  "inline-flex min-h-11 items-center justify-center gap-2 rounded-full bg-g-text px-6 text-[15px] font-medium text-g-bg transition hover:bg-white";
const BTN_SECONDARY =
  "inline-flex min-h-11 items-center justify-center gap-2 rounded-full border border-white/10 bg-g-raised px-6 text-[15px] font-medium text-g-text transition hover:bg-[#2a2a2e]";

type Tone = "yellow" | "green" | "blue" | "pink" | "purple";
const TONE: Record<Tone, string> = {
  yellow: "text-g-yellow",
  green: "text-g-green",
  blue: "text-g-blue",
  pink: "text-g-pink",
  purple: "text-g-purple",
};

function Dot({ tone, className = "" }: { tone: Tone; className?: string }) {
  return <span aria-hidden className={`status-dot ${TONE[tone]} ${className}`} />;
}

function Eyebrow({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <p className={`font-mono text-[12px] uppercase tracking-[0.12em] text-g-ter ${className}`}>
      {children}
    </p>
  );
}

function Muted({ children }: { children: ReactNode }) {
  return <span className="text-g-ter">{children}</span>;
}

function Index() {
  return (
    <div className="min-h-screen bg-g-bg text-g-text antialiased">
      <PromoBanner />
      <Nav />
      <main>
        <Hero />
        <Features />
        <Steps />
        <Emma />
        <Pricing />
        <Download />
        <Faq />
      </main>
      <Footer />
    </div>
  );
}

function Logo({ className = "h-8 w-8" }: { className?: string }) {
  return <img src="/desk-icon.png" alt="" className={`${className} rounded-[22%]`} />;
}

function GetButton({ className = "" }: { className?: string }) {
  return (
    <a href="#download" className={`${BTN_PRIMARY} ${className}`}>
      Get Desk now
    </a>
  );
}

function Nav() {
  const [open, setOpen] = useState(false);
  const links = [
    ["Features", "#features"],
    ["How it works", "#how"],
    ["Emma", "#emma"],
    ["Pricing", "#pricing"],
    ["Download", "#download"],
    ["FAQ", "#faq"],
  ];
  return (
    <header className="sticky top-0 z-30 border-b border-white/[0.06] bg-g-bg/80 backdrop-blur-xl">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between px-5">
        <a href="#" className="flex items-center gap-2.5" aria-label="Desk home">
          <Logo />
          <span className="text-lg font-medium tracking-tight">Desk</span>
        </a>
        <nav className="hidden items-center gap-7 text-[14px] text-g-sub md:flex">
          {links.map(([label, href]) => (
            <a key={href} href={href} className="transition hover:text-g-text">
              {label}
            </a>
          ))}
        </nav>
        <div className="flex items-center gap-2">
          <button
            className="flex h-11 w-11 items-center justify-center rounded-full text-g-text md:hidden"
            aria-label={open ? "Close menu" : "Open menu"}
            aria-expanded={open}
            onClick={() => setOpen(!open)}
          >
            {open ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
          </button>
          <GetButton />
        </div>
      </div>
      {open && (
        <nav className="border-t border-white/[0.07] bg-g-alt px-5 pb-4 md:hidden">
          {links.map(([label, href]) => (
            <a
              key={href}
              href={href}
              onClick={() => setOpen(false)}
              className="flex min-h-11 items-center border-b border-white/[0.05] text-[17px] text-g-text last:border-0"
            >
              {label}
            </a>
          ))}
        </nav>
      )}
    </header>
  );
}

function PhoneMock() {
  return (
    <div className="relative mx-auto w-[300px] sm:w-[340px]">
      <div
        aria-hidden
        className="absolute -inset-10 -z-0 rounded-full bg-[radial-gradient(closest-side,rgba(237,237,239,0.06),transparent)]"
      />
      <div className="relative rounded-[44px] border border-white/10 bg-[#141416] p-3 shadow-[0_40px_80px_-30px_rgba(0,0,0,0.9),inset_0_1px_0_rgba(255,255,255,0.06)]">
        <div className="overflow-hidden rounded-[34px] bg-[#0B0B0C]">
          {/* Mac screen */}
          <div className="relative m-2 aspect-[16/10] overflow-hidden rounded-2xl border border-white/[0.06] bg-[radial-gradient(120%_90%_at_20%_0%,#2a2a2e_0%,#17171a_55%,#0e0e0f_100%)]">
            <div className="absolute inset-x-0 top-0 flex h-4 items-center gap-1 bg-black/30 px-2">
              <span className="h-1.5 w-1.5 rounded-full bg-white/60" />
              <span className="h-1 w-8 rounded bg-white/30" />
              <span className="h-1 w-6 rounded bg-white/20" />
            </div>
            <div className="absolute left-4 top-7 w-[58%] rounded-lg border border-white/[0.08] bg-[#17171a]/95 p-2 shadow-lg">
              <div className="mb-1.5 flex gap-1">
                <span className="h-1.5 w-1.5 rounded-full bg-white/25" />
                <span className="h-1.5 w-1.5 rounded-full bg-white/25" />
                <span className="h-1.5 w-1.5 rounded-full bg-white/25" />
              </div>
              <div className="space-y-1 font-mono text-[7px] leading-tight text-g-green">
                <div>$ desk --emma</div>
                <div className="text-white/60">Checking Wi-Fi… found DNS issue</div>
                <div className="text-white/60">Flushing DNS cache ✓</div>
              </div>
            </div>
            <div className="absolute right-3 top-8 w-[26%] space-y-1.5 rounded-lg border border-white/[0.08] bg-[#17171a]/95 p-2">
              {(["green", "blue", "yellow"] as Tone[]).map((t) => (
                <div key={t} className="flex items-center gap-1.5">
                  <span className={`h-1.5 w-1.5 rounded-full bg-current ${TONE[t]}`} />
                  <span className="h-1 flex-1 rounded bg-white/15" />
                </div>
              ))}
            </div>
            <div className="absolute inset-x-8 bottom-1.5 flex h-4 items-center justify-center gap-1.5 rounded-md border border-white/[0.08] bg-white/[0.06] backdrop-blur">
              {(["blue", "pink", "green", "yellow", "purple"] as Tone[]).map((t) => (
                <span key={t} className={`h-2 w-2 rounded-[3px] bg-current ${TONE[t]}`} />
              ))}
              <span className="h-2 w-2 rounded-[3px] bg-white/70" />
            </div>
          </div>
          {/* toolbar */}
          <div className="flex items-center justify-between px-4 py-2 font-mono text-[9.5px] text-white/70">
            <span>⚙︎</span>
            <span>esc</span>
            <span>⏎</span>
            <span>⌘C</span>
            <span>⌘V</span>
            <span>⌘Z</span>
            <span className="text-g-purple">✦</span>
          </div>
          {/* trackpad */}
          <div className="relative mx-2 mb-2 h-[200px] rounded-3xl border border-white/[0.07] bg-[#17171a]">
            <span className="absolute left-3 top-3 font-mono text-[9px] text-white/30">
              trackpad
            </span>
            <span className="absolute left-[58%] top-[45%] h-8 w-8 rounded-full bg-white/10 blur-md" />
            <span className="absolute left-[calc(58%+10px)] top-[calc(45%+10px)] h-3 w-3 rounded-full bg-g-text shadow-[0_0_12px_rgba(237,237,239,0.6)]" />
          </div>
          <div className="flex items-center justify-between px-5 pb-4">
            <span className="h-9 w-24 rounded-full border border-white/[0.07] bg-[#222225]" />
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-g-text text-g-bg shadow-[0_6px_20px_rgba(237,237,239,0.18)]">
              🎙
            </span>
            <span className="h-9 w-20 rounded-full border border-white/[0.07] bg-[#222225]" />
          </div>
        </div>
      </div>
    </div>
  );
}

function Hero() {
  const bullets: [string, Tone][] = [
    ["Your Mac from anywhere", "green"],
    ["iPhone and iPad", "blue"],
    ["All your Macs in one app", "yellow"],
    ["No monitor needed", "purple"],
  ];
  return (
    <section className="mx-auto grid max-w-6xl items-center gap-14 px-5 pb-20 pt-12 md:grid-cols-2 md:pt-20">
      <div>
        <span className="inline-flex items-center gap-2.5 rounded-full border border-white/10 bg-g-raised px-3.5 py-1.5 font-mono text-[12px] text-g-sub">
          <Dot tone="purple" /> Now with Emma, your AI Mac tech
        </span>
        <h1 className="mt-6 text-[48px] font-light leading-[1.02] tracking-[-0.045em] sm:text-[68px]">
          Your Mac,
          <br />
          <Muted>in your hands.</Muted>
        </h1>
        <p className="mt-6 max-w-md text-[17px] leading-relaxed text-g-sub">
          Desk turns your iPhone into a full remote desktop for your Mac — the screen on top, a real
          trackpad and Mac keyboard below. When something breaks, an AI IT partner fixes it with
          you.
        </p>
        <div className="mt-8 flex flex-wrap items-center gap-3">
          <GetButton className="h-12 px-7 text-base" />
          <a href="#how" className={`${BTN_SECONDARY} h-12 text-base`}>
            How it works
          </a>
        </div>
        <ul className="mt-9 grid max-w-md grid-cols-2 gap-x-6 gap-y-3 text-[14px] text-g-sub">
          {bullets.map(([t, tone]) => (
            <li key={t} className="flex items-center gap-2.5">
              <Dot tone={tone} />
              {t}
            </li>
          ))}
        </ul>
      </div>
      <PhoneMock />
    </section>
  );
}

const features = [
  {
    icon: MonitorSmartphone,
    tone: "blue" as Tone,
    title: "Built for your iPhone",
    body: "Screen on top, trackpad below — designed around one hand, including the iPhone Fold. Rotate for a full-screen Mac.",
  },
  {
    icon: Keyboard,
    tone: "yellow" as Tone,
    title: "Real keyboard support",
    body: "A full Mac keyboard on screen, or pair a hardware keyboard: your layout, shortcuts and key repeat work like it's plugged in.",
  },
  {
    icon: Laptop,
    tone: "green" as Tone,
    title: "No monitor needed",
    body: "Desk adds a virtual display sized for your phone, so a Mac mini with no screen still gives you a full desktop.",
  },
  {
    icon: Moon,
    tone: "purple" as Tone,
    title: "Sleep and wake from your phone",
    body: "Done for the day? Tap Sleep. Back later? Wake it, then type your password with the Desk keyboard.",
  },
  {
    icon: ShieldCheck,
    tone: "green" as Tone,
    title: "Private by design",
    body: "Your screen goes straight from Mac to iPhone, end-to-end encrypted. Pairing needs the code shown on your Mac.",
  },
  {
    icon: Globe,
    tone: "pink" as Tone,
    title: "From anywhere",
    body: "At home over Wi-Fi, anywhere else with Tailscale. Find any of your Macs by its 9-digit Desk ID.",
  },
];

function Features() {
  return (
    <section id="features" className="mx-auto max-w-6xl px-5 py-20">
      <Eyebrow>Features</Eyebrow>
      <h2 className={`mt-4 max-w-2xl ${H2}`}>
        Everything you'd do at your desk. <Muted>From the couch.</Muted>
      </h2>
      <div className="mt-12 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        {features.map((f) => (
          <div key={f.title} className={`${CARD} p-6`}>
            <div className="flex items-center justify-between">
              <span className="flex h-10 w-10 items-center justify-center rounded-xl border border-white/10 bg-g-raised text-g-text">
                <f.icon className="h-[18px] w-[18px]" strokeWidth={1.75} />
              </span>
              <Dot tone={f.tone} />
            </div>
            <h3 className="mt-5 text-[17px] font-medium tracking-tight">{f.title}</h3>
            <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{f.body}</p>
          </div>
        ))}
      </div>
    </section>
  );
}

function Steps() {
  const steps = [
    {
      tone: "purple" as Tone,
      title: (
        <>
          Open Desk for Mac and <span className="text-g-text">start sharing</span> your Mac.
        </>
      ),
      body: "Give Desk Screen Recording and Accessibility permissions, and leave your Mac awake and signed in.",
    },
    {
      tone: "yellow" as Tone,
      title: (
        <>
          Scan one code to <span className="text-g-text">pair on Wi-Fi.</span>
        </>
      ),
      body: "Scan the QR code on your Mac with Desk on your iPhone, or type the Desk ID and 6-digit pairing code.",
    },
    {
      tone: "green" as Tone,
      title: (
        <>
          Add Tailscale and <span className="text-g-text">take it anywhere.</span>
        </>
      ),
      body: "Connect both devices to your own Tailscale network. Desk finds your Mac's Tailscale address by itself.",
    },
  ];
  return (
    <section id="how" className="border-y border-white/[0.05] bg-g-alt">
      <div className="mx-auto max-w-6xl px-5 py-20">
        <Eyebrow>How it works</Eyebrow>
        <h2 className={`mt-4 ${H2}`}>
          Set up in <Muted>two minutes.</Muted>
        </h2>
        <ol className="mt-12 grid gap-3 md:grid-cols-3">
          {steps.map((s, i) => (
            <li key={i} className={`${CARD} p-7`}>
              <div className="flex items-center justify-between font-mono text-[12px] text-g-ter">
                <span>{String(i + 1).padStart(2, "0")} / 03</span>
                <Dot tone={s.tone} />
              </div>
              <h3 className="mt-8 text-[22px] font-light leading-snug tracking-[-0.02em] text-g-ter">
                {s.title}
              </h3>
              <p className="mt-3 text-[14.5px] leading-relaxed text-g-sub">{s.body}</p>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}

function Emma() {
  const chat = [
    { me: true, text: "My Wi-Fi keeps dropping." },
    { me: false, text: "Let's check your network. I'll run two read-only diagnostics." },
    { cmd: "networksetup -getinfo Wi-Fi", risk: "Read only" },
    {
      me: false,
      text: "Your DNS server is timing out. Flushing the DNS cache usually fixes this — approve?",
    },
    { cmd: "dscacheutil -flushcache", risk: "Low risk · admin" },
  ];
  const points: [string, Tone][] = [
    ["Diagnoses slow Macs, Wi-Fi, disk space, crashes, printers", "yellow"],
    ["Talks you through it out loud, hands-free", "blue"],
    ["You approve every change. Admin steps ask for the Mac's password", "green"],
  ];
  return (
    <section id="emma" className="px-3 py-20 sm:px-5">
      <div className="mx-auto grid max-w-6xl items-center gap-10 overflow-hidden rounded-[24px] border border-white/[0.07] bg-g-alt px-6 py-14 sm:px-12 md:grid-cols-2">
        <div>
          <span className="inline-flex items-center gap-2.5 rounded-full border border-white/10 bg-g-raised px-3.5 py-1.5 font-mono text-[12px] text-g-sub">
            <Dot tone="purple" /> Emma · AI Mac tech
          </span>
          <h2 className={`mt-6 ${H2}`}>
            An IT partner that <Muted>works on your Mac with you.</Muted>
          </h2>
          <p className="mt-5 text-[16px] leading-relaxed text-g-sub">
            Describe the problem. Emma looks at your Mac's screen and system, runs safe diagnostics,
            explains what it finds and proposes fixes. Nothing that changes your Mac runs until you
            tap Run — and dangerous commands are always blocked.
          </p>
          <ul className="mt-7 space-y-3.5 text-[15px] text-g-text/85">
            {points.map(([t, tone]) => (
              <li key={t} className="flex items-start gap-3">
                <Dot tone={tone} className="mt-[7px]" />
                {t}
              </li>
            ))}
          </ul>
        </div>
        <div className={`${CARD} space-y-3 p-4 sm:p-5`}>
          <div className="flex items-center justify-between border-b border-white/[0.06] pb-3 font-mono text-[12px] text-g-ter">
            <span className="flex items-center gap-2 text-g-sub">
              <Dot tone="green" /> Emma
            </span>
            <span>MacBook Pro · online</span>
          </div>
          {chat.map((m, i) =>
            "cmd" in m ? (
              <div key={i} className="rounded-2xl border border-white/10 bg-g-raised p-3.5">
                <div className="flex items-center justify-between font-mono text-[11.5px]">
                  <span className="text-g-sub">Proposed step</span>
                  <span className="rounded-full border border-g-green/20 bg-g-green/10 px-2 py-0.5 text-g-green">
                    {m.risk}
                  </span>
                </div>
                <div className="mt-2 rounded-xl border border-white/[0.06] bg-g-bg px-3 py-2 font-mono text-[12.5px] text-g-text/75">
                  {m.cmd}
                </div>
                <div className="mt-2.5 flex gap-2">
                  <span className="flex h-10 flex-1 items-center justify-center rounded-full bg-g-text text-[14px] font-medium text-g-bg">
                    Run on Mac
                  </span>
                  <span className="flex h-10 w-20 items-center justify-center rounded-full border border-white/10 bg-white/[0.04] text-[14px] font-medium text-g-text">
                    Skip
                  </span>
                </div>
              </div>
            ) : (
              <div key={i} className={`flex ${m.me ? "justify-end" : ""}`}>
                <div
                  className={`max-w-[85%] text-[14.5px] leading-relaxed ${
                    m.me
                      ? "rounded-2xl rounded-br-md border border-white/10 bg-g-raised px-4 py-2.5 text-g-text"
                      : "flex gap-2.5 px-1 py-1 text-g-text/85"
                  }`}
                >
                  {!m.me && <Dot tone="purple" className="mt-[7px]" />}
                  <span>{m.text}</span>
                </div>
              </div>
            ),
          )}
        </div>
      </div>
    </section>
  );
}

function Download() {
  const steps =
    "mt-5 flex-1 list-decimal space-y-2 pl-5 text-[14.5px] leading-relaxed text-g-sub marker:font-mono marker:text-[12px] marker:text-g-ter";
  return (
    <section id="download" className="mx-auto max-w-6xl px-5 py-20">
      <Eyebrow>Download</Eyebrow>
      <h2 className={`mt-4 ${H2}`}>
        Get Desk. <Muted>One app does the rest.</Muted>
      </h2>
      <p className="mt-4 max-w-xl text-[16px] leading-relaxed text-g-sub">
        Download one app for your Mac. It puts Desk on your iPhone for you, and keeps it up to date.
      </p>
      <div className="mt-12 grid gap-3 md:grid-cols-2">
        <div className={`${CARD} flex flex-col p-7`}>
          <span className="flex h-11 w-11 items-center justify-center rounded-xl border border-white/10 bg-g-raised text-g-text">
            <Apple className="h-5 w-5" strokeWidth={1.75} />
          </span>
          <h3 className="mt-5 text-[22px] font-light tracking-[-0.02em]">Desk for Mac</h3>
          <p className="mt-2 font-mono text-[12px] text-g-ter">
            macOS 14 Sonoma or later · Apple silicon and Intel
          </p>
          <ol className={steps}>
            <li>Open Desk.dmg and drag Desk to Applications.</li>
            <li>The first time, right-click Desk › Open › Open (it isn't from the App Store).</li>
            <li>
              Plug in your iPhone and sign in with your Apple ID. Desk installs the iPhone app.
            </li>
            <li>Allow Screen Recording and Accessibility when Desk asks.</li>
          </ol>
          <a href={DMG_URL} className={`${BTN_PRIMARY} mt-7 h-12 text-base`}>
            <ArrowDownToLine className="h-4 w-4" /> Download for Mac (.dmg)
          </a>
        </div>
        <div className={`${CARD} flex flex-col p-7`}>
          <span className="flex h-11 w-11 items-center justify-center rounded-xl border border-white/10 bg-g-raised text-g-text">
            <Smartphone className="h-5 w-5" strokeWidth={1.75} />
          </span>
          <h3 className="mt-5 text-[22px] font-light tracking-[-0.02em]">Desk for iPhone</h3>
          <p className="mt-2 font-mono text-[12px] text-g-ter">iOS 17 or later · iPhone and iPad</p>
          <ol className={steps}>
            <li>Desk for Mac installs it: plug in your iPhone and click Put Desk on my iPhone.</li>
            <li>
              On the iPhone: Settings › General › VPN & Device Management › trust your Apple ID.
            </li>
            <li>Desk for Mac renews it every week and installs updates on its own.</li>
          </ol>
          <a href={IPA_URL} className={`${BTN_SECONDARY} mt-7 h-12 text-base`}>
            <ArrowDownToLine className="h-4 w-4" /> Or download the .ipa yourself
          </a>
        </div>
      </div>
    </section>
  );
}

function PromoBanner() {
  const [hidden, setHidden] = useState(false);
  if (hidden || !promoActive()) return null;
  return (
    <div className="relative border-b border-white/[0.06] bg-g-alt text-g-sub">
      <a
        href="#pricing"
        className="mx-auto flex min-h-11 max-w-6xl items-center justify-center gap-2.5 px-12 py-2.5 text-center font-mono text-[12.5px]"
      >
        <Dot tone="green" />
        <span>
          <span className="text-g-text">{PROMO.label}:</span>{" "}
          <span className="text-g-green">{PROMO.percent}% off</span> Desk Unlimited, monthly and
          yearly. No code needed. Ends {PROMO.endsText}.
        </span>
        <span className="hidden text-g-text underline decoration-white/30 underline-offset-4 sm:inline">
          See prices
        </span>
      </a>
      <button
        onClick={() => setHidden(true)}
        aria-label="Hide sale banner"
        className="absolute right-1 top-1/2 flex h-11 w-11 -translate-y-1/2 items-center justify-center text-g-ter transition hover:text-g-text"
      >
        <X className="h-4 w-4" />
      </button>
    </div>
  );
}

function Pricing() {
  const onSale = promoActive();
  const plans = [
    {
      name: "Yearly",
      cents: 2999,
      unit: "year",
      sub: true,
      badge: "Most popular",
      note: "4 days free, then billed yearly. Save 50% vs monthly.",
    },
    {
      name: "Monthly",
      cents: 499,
      unit: "month",
      sub: true,
      note: "4 days free, then billed monthly.",
    },
    {
      name: "24-hour pass",
      cents: 99,
      unit: "24 hours",
      sub: false,
      note: "Pay once. No subscription.",
    },
  ];
  const perks = [
    "Unlimited use, no time limits",
    "Unlimited devices on one plan",
    "Emma, AI Mac tech",
    "Full keyboard, trackpad and dictation",
  ];
  return (
    <section id="pricing" className="border-y border-white/[0.05] bg-g-alt">
      <div className="mx-auto max-w-6xl px-5 py-20">
        <div className="max-w-2xl">
          <Eyebrow>Pricing</Eyebrow>
          <h2 className={`mt-4 ${H2}`}>
            Simple pricing. <Muted>Free for 4 days.</Muted>
          </h2>
          <p className="mt-4 text-[16px] leading-relaxed text-g-sub">
            Try everything free for 4 days, no card needed. Then pick a plan. One plan covers every
            iPhone, iPad and Mac you own.
          </p>
        </div>
        <div className="mt-7 inline-flex items-center gap-2.5 rounded-full border border-white/10 bg-g-raised px-4 py-2 font-mono text-[12.5px] text-g-text">
          <Dot tone="green" />
          Unlimited devices on every plan
        </div>
        <div className="mt-10 grid gap-3 md:grid-cols-3">
          {plans.map((p) => {
            const discounted = onSale && p.sub;
            return (
              <div
                key={p.name}
                className={`relative flex flex-col p-7 ${
                  p.badge
                    ? `rounded-[18px] border border-white/[0.16] bg-g-raised shadow-[inset_0_1px_0_rgba(255,255,255,0.1),0_30px_60px_-30px_rgba(0,0,0,0.8)]`
                    : CARD
                }`}
              >
                <div className="flex items-center justify-between gap-3">
                  <h3 className="text-[17px] font-medium tracking-tight">{p.name}</h3>
                  {p.badge && (
                    <span className="rounded-full bg-g-text px-2.5 py-0.5 font-mono text-[11px] font-medium text-g-bg">
                      {p.badge}
                    </span>
                  )}
                </div>
                <div className="mt-5 flex flex-wrap items-baseline gap-x-2 gap-y-1">
                  {discounted && (
                    <span className="font-mono text-[15px] text-g-ter line-through">
                      {money(p.cents)}
                    </span>
                  )}
                  <span className="text-[44px] font-light leading-none tracking-[-0.04em]">
                    {money(discounted ? sale(p.cents) : p.cents)}
                  </span>
                  <span className="font-mono text-[12.5px] text-g-ter">/ {p.unit}</span>
                </div>
                {discounted && (
                  <p className="mt-3 font-mono text-[12.5px] text-g-green">
                    {PROMO.label}: {PROMO.percent}% off your first {p.unit}
                  </p>
                )}
                <p className="mt-3 font-mono text-[12.5px] leading-relaxed text-g-ter">{p.note}</p>
                <ul className="mt-6 space-y-2.5 border-t border-white/[0.07] pt-6 text-[14.5px] text-g-text/90">
                  {perks.map((perk) => (
                    <li key={perk} className="flex items-start gap-2.5">
                      <Check className="mt-0.5 h-4 w-4 shrink-0 text-g-green" aria-hidden />
                      {perk}
                    </li>
                  ))}
                </ul>
                <a
                  href="#download"
                  className={`mt-8 h-12 text-[15px] ${p.badge ? BTN_PRIMARY : BTN_SECONDARY}`}
                >
                  {p.sub ? "Start free trial" : "Get the app"}
                </a>
              </div>
            );
          })}
        </div>
        <p className="mt-6 font-mono text-[12px] leading-relaxed text-g-ter">
          Buy in the Desk app on your iPhone. Payments are handled securely by Stripe. Cancel any
          time in the app under Your plan.
        </p>
      </div>
    </section>
  );
}

function Faq() {
  const faqs = [
    [
      "Do I need to be on the same Wi-Fi?",
      "No. On the same Wi-Fi, Desk finds your Mac automatically. Anywhere else, install Tailscale on both devices and sign in to the same account; Desk uses your Mac's Tailscale address.",
    ],
    [
      "Is my screen sent through a server?",
      "No. The picture and your input go directly between your iPhone and your Mac, encrypted end to end with keys created when you pair. The Desk server only helps you look up a Mac by its Desk ID and runs Emma.",
    ],
    [
      "What can Emma do on my Mac?",
      "It runs read-only diagnostics on its own and asks before anything that changes your Mac. Commands that could erase data, disable security or read passwords are blocked on the Mac itself. You can turn commands off in Desk for Mac at any time.",
    ],
    [
      "Can I close my MacBook's lid?",
      "Yes, while it's plugged into power. Turn on the iPhone-sized display in Desk so macOS keeps a desktop to show.",
    ],
    [
      "How many devices can I use?",
      "As many as you like. One plan covers all your iPhones, iPads and Macs. In the app, open Your plan, tap Add another device, and type the code on the other device.",
    ],
    [
      "Do I need a card for the free trial?",
      "No. Start the 4-day trial with just an email. Add a card before it ends to keep going, or do nothing and it simply stops.",
    ],
    [
      "How does the iPhone app get installed?",
      "Desk for iPhone isn't on the App Store yet, so Desk for Mac installs it for you, signed with your own Apple ID. With a free Apple ID that signing lasts 7 days; Desk for Mac renews it and installs new versions on its own whenever your iPhone is plugged in or on the same Wi-Fi.",
    ],
  ];
  return (
    <section id="faq" className="mx-auto max-w-3xl px-5 py-20">
      <Eyebrow>FAQ</Eyebrow>
      <h2 className={`mt-4 ${H2}`}>
        Questions. <Muted>Answered.</Muted>
      </h2>
      <div className={`${CARD} mt-10 divide-y divide-white/[0.07] px-6`}>
        {faqs.map(([q, a]) => (
          <details key={q} className="group py-4">
            <summary className="flex min-h-11 cursor-pointer list-none items-center justify-between text-[16px] font-medium text-g-text [&::-webkit-details-marker]:hidden">
              {q}
              <span
                aria-hidden
                className="ml-4 flex h-7 w-7 shrink-0 items-center justify-center rounded-lg border border-white/10 bg-g-raised font-mono text-[14px] text-g-sub transition group-open:rotate-45"
              >
                +
              </span>
            </summary>
            <p className="mt-2 pb-1 text-[14.5px] leading-relaxed text-g-sub">{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}

function Footer() {
  return (
    <footer className="border-t border-white/[0.06]">
      <div className="mx-auto flex max-w-6xl flex-col items-center justify-between gap-4 px-5 py-10 font-mono text-[12px] text-g-ter sm:flex-row">
        <div className="flex items-center gap-2.5">
          <Logo className="h-6 w-6" />
          <span className="font-sans text-[14px] font-medium text-g-text">Desk</span>
          <span>· Your Mac, in your hands.</span>
        </div>
        <div className="flex gap-6">
          <a href="#download" className="flex min-h-11 items-center hover:text-g-text">
            Download
          </a>
          <a href="#faq" className="flex min-h-11 items-center hover:text-g-text">
            FAQ
          </a>
        </div>
      </div>
    </footer>
  );
}
