import { createFileRoute } from "@tanstack/react-router";
import { useState } from "react";
import {
  Apple,
  ArrowDownToLine,
  Check,
  Infinity as InfinityIcon,
  Tag,
  Globe,
  Keyboard,
  Laptop,
  Lock,
  Menu,
  MonitorSmartphone,
  Moon,
  ScanLine,
  ShieldCheck,
  Smartphone,
  Sparkles,
  Volume2,
  Wand2,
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
          "Desk turns your iPhone into a remote desktop for your Mac, with Geek Squad: an AI IT partner that diagnoses and fixes your Mac with you.",
      },
      { property: "og:title", content: "Desk — Your Mac, in your hands" },
      {
        property: "og:description",
        content:
          "Control your Mac from your iPhone. Trackpad, full keyboard, and an AI IT partner built in.",
      },
    ],
  }),
  component: Index,
});

function Index() {
  return (
    <div className="min-h-screen bg-background text-desk-ink antialiased">
      <PromoBanner />
      <Nav />
      <main>
        <Hero />
        <Features />
        <Steps />
        <GeekSquad />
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
    <a
      href="#download"
      className={`inline-flex min-h-11 items-center justify-center rounded-full bg-desk-ink px-6 text-[15px] font-semibold text-white shadow-[0_8px_24px_-8px_rgba(0,0,0,0.45)] transition hover:opacity-90 ${className}`}
    >
      Get Desk now
    </a>
  );
}

function Nav() {
  const [open, setOpen] = useState(false);
  const links = [
    ["Features", "#features"],
    ["How it works", "#how"],
    ["Geek Squad", "#geek-squad"],
    ["Pricing", "#pricing"],
    ["Download", "#download"],
    ["FAQ", "#faq"],
  ];
  return (
    <header className="sticky top-0 z-30 bg-background/80 backdrop-blur-xl">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between px-5">
        <a href="#" className="flex items-center gap-2.5" aria-label="Desk home">
          <Logo />
          <span className="text-lg font-bold tracking-tight">Desk</span>
        </a>
        <nav className="hidden items-center gap-8 text-[15px] font-medium text-desk-ink/70 md:flex">
          {links.map(([label, href]) => (
            <a key={href} href={href} className="transition hover:text-desk-ink">
              {label}
            </a>
          ))}
        </nav>
        <div className="flex items-center gap-2">
          <button
            className="flex h-11 w-11 items-center justify-center md:hidden"
            aria-label={open ? "Close menu" : "Open menu"}
            onClick={() => setOpen(!open)}
          >
            {open ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
          </button>
          <GetButton />
        </div>
      </div>
      {open && (
        <nav className="border-t border-black/5 px-5 pb-4 md:hidden">
          {links.map(([label, href]) => (
            <a
              key={href}
              href={href}
              onClick={() => setOpen(false)}
              className="flex min-h-11 items-center text-[17px] font-medium"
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
      <div className="rounded-[44px] bg-[#111114] p-3 shadow-[0_40px_80px_-30px_rgba(0,0,0,0.6)] ring-1 ring-black/40">
        <div className="overflow-hidden rounded-[34px] bg-[#0A0A0C]">
          {/* Mac screen */}
          <div className="relative m-2 aspect-[16/10] overflow-hidden rounded-2xl bg-gradient-to-b from-[#ff9a3c] via-[#e2657a] to-[#6c4cff]">
            <div className="absolute inset-x-0 top-0 flex h-4 items-center gap-1 bg-black/25 px-2">
              <span className="h-1.5 w-1.5 rounded-full bg-white/70" />
              <span className="h-1 w-8 rounded bg-white/50" />
              <span className="h-1 w-6 rounded bg-white/40" />
            </div>
            <div className="absolute left-4 top-7 w-[58%] rounded-lg bg-[#1d1d22]/90 p-2 shadow-lg">
              <div className="mb-1.5 flex gap-1">
                <span className="h-1.5 w-1.5 rounded-full bg-[#ff5f57]" />
                <span className="h-1.5 w-1.5 rounded-full bg-[#febc2e]" />
                <span className="h-1.5 w-1.5 rounded-full bg-[#28c840]" />
              </div>
              <div className="space-y-1 font-mono text-[7px] leading-tight text-[#9be29b]">
                <div>$ desk --geek-squad</div>
                <div className="text-white/70">Checking Wi-Fi… found DNS issue</div>
                <div className="text-white/70">Flushing DNS cache ✓</div>
              </div>
            </div>
            <div className="absolute inset-x-6 bottom-1.5 flex h-4 items-center justify-center gap-1 rounded-md bg-white/25 backdrop-blur">
              {["#0a84ff", "#ff453a", "#30d158", "#ffd60a", "#bf5af2", "#ffffff"].map((c) => (
                <span key={c} className="h-2.5 w-2.5 rounded-[4px]" style={{ background: c }} />
              ))}
            </div>
          </div>
          {/* toolbar */}
          <div className="flex items-center justify-between px-4 py-2 text-[10px] font-semibold text-white/85">
            <span>⚙︎</span>
            <span className="flex gap-1.5">
              <span className="h-3.5 w-3.5 rounded bg-[#0a84ff]" />
              <span className="h-3.5 w-3.5 rounded bg-[#ff453a]" />
              <span className="h-3.5 w-3.5 rounded bg-white/90" />
            </span>
            <span>esc</span>
            <span>⏎</span>
            <span>⌘C</span>
            <span>⌘V</span>
            <span>⌘Z</span>
            <span className="text-[#a78bfa]">✦</span>
          </div>
          {/* trackpad */}
          <div className="relative mx-2 mb-2 h-[200px] rounded-3xl border border-white/10 bg-[#141417]">
            <span className="absolute left-[58%] top-[45%] h-8 w-8 rounded-full bg-[#0a84ff]/40 blur-md" />
            <span className="absolute left-[calc(58%+10px)] top-[calc(45%+10px)] h-3 w-3 rounded-full bg-[#7fbfff]" />
          </div>
          <div className="flex items-center justify-between px-5 pb-4">
            <span className="h-9 w-24 rounded-full bg-[#2a2a2e]" />
            <span className="flex h-12 w-12 items-center justify-center rounded-full bg-[#0a84ff] text-white shadow-[0_6px_16px_rgba(10,132,255,0.5)]">
              🎙
            </span>
            <span className="h-9 w-20 rounded-full bg-[#2a2a2e]" />
          </div>
        </div>
      </div>
    </div>
  );
}

function Hero() {
  return (
    <section className="mx-auto grid max-w-6xl items-center gap-12 px-5 pb-20 pt-10 md:grid-cols-2 md:pt-16">
      <div>
        <span className="inline-flex items-center gap-2 rounded-full bg-white px-3.5 py-1.5 text-[13px] font-semibold text-desk-purple shadow-sm">
          <Sparkles className="h-3.5 w-3.5" /> Now with Geek Squad AI
        </span>
        <h1 className="mt-5 text-[44px] font-bold leading-[1.05] tracking-tight sm:text-[60px]">
          Your Mac,
          <br />
          <span className="text-desk-purple">in your hands.</span>
        </h1>
        <p className="mt-5 max-w-md text-[18px] leading-relaxed text-desk-ink/65">
          Desk turns your iPhone into a full remote desktop for your Mac — the screen on top, a real
          trackpad and Mac keyboard below. When something breaks, an AI IT partner fixes it with
          you.
        </p>
        <div className="mt-8 flex flex-wrap items-center gap-3">
          <GetButton className="h-12 px-7 text-base" />
          <a
            href="#how"
            className="inline-flex h-12 items-center rounded-full bg-white px-6 text-base font-semibold shadow-sm transition hover:shadow"
          >
            How it works
          </a>
        </div>
        <ul className="mt-8 grid max-w-md grid-cols-2 gap-x-6 gap-y-2 text-[15px] text-desk-ink/70">
          {[
            "Your Mac from anywhere",
            "iPhone and iPad",
            "All your Macs in one app",
            "No monitor needed",
          ].map((t) => (
            <li key={t} className="flex items-center gap-2">
              <span className="h-1.5 w-1.5 rounded-full bg-desk-orange" />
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
    color: "text-desk-purple bg-desk-purple/10",
    title: "Built for your iPhone",
    body: "Screen on top, trackpad below — designed around one hand, including the iPhone Fold. Rotate for a full-screen Mac.",
  },
  {
    icon: Keyboard,
    color: "text-desk-orange bg-desk-orange/10",
    title: "Real keyboard support",
    body: "A full Mac keyboard on screen, or pair a hardware keyboard: your layout, shortcuts and key repeat work like it's plugged in.",
  },
  {
    icon: Laptop,
    color: "text-desk-teal bg-desk-teal/10",
    title: "No monitor needed",
    body: "Desk adds a virtual display sized for your phone, so a Mac mini with no screen still gives you a full desktop.",
  },
  {
    icon: Moon,
    color: "text-desk-blue bg-desk-blue/10",
    title: "Sleep and wake from your phone",
    body: "Done for the day? Tap Sleep. Back later? Wake it, then type your password with the Desk keyboard.",
  },
  {
    icon: ShieldCheck,
    color: "text-desk-purple bg-desk-purple/10",
    title: "Private by design",
    body: "Your screen goes straight from Mac to iPhone, end-to-end encrypted. Pairing needs the code shown on your Mac.",
  },
  {
    icon: Globe,
    color: "text-desk-orange bg-desk-orange/10",
    title: "From anywhere",
    body: "At home over Wi-Fi, anywhere else with Tailscale. Find any of your Macs by its 9-digit Desk ID.",
  },
];

function Features() {
  return (
    <section id="features" className="mx-auto max-w-6xl px-5 py-16">
      <h2 className="max-w-2xl text-[34px] font-bold leading-tight tracking-tight sm:text-[44px]">
        Everything you'd do at your desk.
        <span className="text-desk-ink/40"> From the couch.</span>
      </h2>
      <div className="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {features.map((f) => (
          <div
            key={f.title}
            className="rounded-[28px] bg-white p-7 shadow-[0_1px_2px_rgba(0,0,0,0.04)]"
          >
            <span className={`flex h-11 w-11 items-center justify-center rounded-2xl ${f.color}`}>
              <f.icon className="h-5 w-5" />
            </span>
            <h3 className="mt-5 text-[19px] font-semibold">{f.title}</h3>
            <p className="mt-2 text-[15px] leading-relaxed text-desk-ink/60">{f.body}</p>
          </div>
        ))}
      </div>
    </section>
  );
}

function Steps() {
  const steps = [
    {
      icon: ArrowDownToLine,
      accent: "text-desk-purple",
      title: (
        <>
          Open Desk for Mac and <span className="text-desk-purple">start sharing</span> your Mac.
        </>
      ),
      body: "Give Desk Screen Recording and Accessibility permissions, and leave your Mac awake and signed in.",
    },
    {
      icon: ScanLine,
      accent: "text-desk-orange",
      title: (
        <>
          Scan one code to <span className="text-desk-orange">pair on Wi-Fi.</span>
        </>
      ),
      body: "Scan the QR code on your Mac with Desk on your iPhone, or type the Desk ID and 6-digit pairing code.",
    },
    {
      icon: Globe,
      accent: "text-desk-teal",
      title: (
        <>
          Add Tailscale and <span className="text-desk-teal">take it anywhere.</span>
        </>
      ),
      body: "Connect both devices to your own Tailscale network. Desk finds your Mac's Tailscale address by itself.",
    },
  ];
  return (
    <section id="how" className="mx-auto max-w-6xl px-5 py-16">
      <h2 className="text-[34px] font-bold tracking-tight sm:text-[44px]">
        Set up in two minutes.
      </h2>
      <div className="mt-10 grid gap-4 md:grid-cols-3">
        {steps.map((s, i) => (
          <div key={i} className="rounded-[28px] bg-white p-8 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
            <s.icon className={`h-7 w-7 ${s.accent}`} />
            <h3 className="mt-6 text-[24px] font-bold leading-snug tracking-tight">{s.title}</h3>
            <p className="mt-3 text-[16px] leading-relaxed text-desk-ink/55">{s.body}</p>
          </div>
        ))}
      </div>
    </section>
  );
}

function GeekSquad() {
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
  return (
    <section id="geek-squad" className="px-3 py-16 sm:px-5">
      <div className="mx-auto grid max-w-6xl items-center gap-10 overflow-hidden rounded-[36px] bg-desk-ink px-6 py-14 text-white sm:px-12 md:grid-cols-2">
        <div>
          <span className="inline-flex items-center gap-2 rounded-full bg-white/10 px-3.5 py-1.5 text-[13px] font-semibold text-[#b9a6ff]">
            <Sparkles className="h-3.5 w-3.5" /> Geek Squad
          </span>
          <h2 className="mt-5 text-[34px] font-bold leading-tight tracking-tight sm:text-[44px]">
            An IT partner that works on your Mac with you.
          </h2>
          <p className="mt-4 text-[17px] leading-relaxed text-white/65">
            Describe the problem. Geek Squad looks at your Mac's screen and system, runs safe
            diagnostics, explains what it finds and proposes fixes. Nothing that changes your Mac
            runs until you tap Run — and dangerous commands are always blocked.
          </p>
          <ul className="mt-6 space-y-3 text-[15px] text-white/80">
            <li className="flex items-center gap-3">
              <Wand2 className="h-4 w-4 text-[#b9a6ff]" /> Diagnoses slow Macs, Wi-Fi, disk space,
              crashes, printers
            </li>
            <li className="flex items-center gap-3">
              <Volume2 className="h-4 w-4 text-[#b9a6ff]" /> Talks you through it out loud,
              hands-free
            </li>
            <li className="flex items-center gap-3">
              <Lock className="h-4 w-4 text-[#b9a6ff]" /> You approve every change. Admin steps ask
              for the Mac's password
            </li>
          </ul>
        </div>
        <div className="space-y-3 rounded-[28px] bg-[#1c1c1f] p-5">
          {chat.map((m, i) =>
            "cmd" in m ? (
              <div key={i} className="rounded-2xl bg-[#2a2a2e] p-3.5">
                <div className="flex items-center justify-between text-[12px] font-semibold">
                  <span className="text-white/80">Proposed step</span>
                  <span className="rounded-full bg-[#30d158]/15 px-2 py-0.5 text-[#30d158]">
                    {m.risk}
                  </span>
                </div>
                <div className="mt-2 rounded-xl bg-black/40 px-3 py-2 font-mono text-[13px] text-white/70">
                  {m.cmd}
                </div>
                <div className="mt-2.5 flex gap-2">
                  <span className="flex h-10 flex-1 items-center justify-center rounded-xl bg-desk-purple text-[14px] font-semibold">
                    Run on Mac
                  </span>
                  <span className="flex h-10 w-20 items-center justify-center rounded-xl bg-white/10 text-[14px] font-semibold">
                    Skip
                  </span>
                </div>
              </div>
            ) : (
              <div key={i} className={`flex ${m.me ? "justify-end" : ""}`}>
                <div
                  className={`max-w-[85%] rounded-2xl px-4 py-2.5 text-[15px] ${
                    m.me ? "bg-[#0a84ff] text-white" : "bg-transparent text-white/85"
                  }`}
                >
                  {!m.me && <Sparkles className="mr-1.5 inline h-3.5 w-3.5 text-[#b9a6ff]" />}
                  {m.text}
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
  return (
    <section id="download" className="mx-auto max-w-6xl px-5 py-16">
      <h2 className="text-[34px] font-bold tracking-tight sm:text-[44px]">Get Desk.</h2>
      <p className="mt-3 max-w-xl text-[17px] text-desk-ink/60">
        Download one app for your Mac. It puts Desk on your iPhone for you, and keeps it up to date.
      </p>
      <div className="mt-10 grid gap-4 md:grid-cols-2">
        <div className="flex flex-col rounded-[28px] bg-white p-8 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
          <span className="flex h-12 w-12 items-center justify-center rounded-2xl bg-desk-ink text-white">
            <Apple className="h-6 w-6" />
          </span>
          <h3 className="mt-5 text-[24px] font-bold">Desk for Mac</h3>
          <p className="mt-2 text-[15px] text-desk-ink/60">
            macOS 14 Sonoma or later · Apple silicon and Intel
          </p>
          <ol className="mt-5 flex-1 list-decimal space-y-1.5 pl-5 text-[15px] text-desk-ink/70">
            <li>Open Desk.dmg and drag Desk to Applications.</li>
            <li>The first time, right-click Desk › Open › Open (it isn't from the App Store).</li>
            <li>
              Plug in your iPhone and sign in with your Apple ID. Desk installs the iPhone app.
            </li>
            <li>Allow Screen Recording and Accessibility when Desk asks.</li>
          </ol>
          <a
            href={DMG_URL}
            className="mt-7 inline-flex h-12 items-center justify-center gap-2 rounded-full bg-desk-ink px-6 text-base font-semibold text-white transition hover:opacity-90"
          >
            <ArrowDownToLine className="h-4 w-4" /> Download for Mac (.dmg)
          </a>
        </div>
        <div className="flex flex-col rounded-[28px] bg-white p-8 shadow-[0_1px_2px_rgba(0,0,0,0.04)]">
          <span className="flex h-12 w-12 items-center justify-center rounded-2xl bg-desk-purple text-white">
            <Smartphone className="h-6 w-6" />
          </span>
          <h3 className="mt-5 text-[24px] font-bold">Desk for iPhone</h3>
          <p className="mt-2 text-[15px] text-desk-ink/60">iOS 17 or later · iPhone and iPad</p>
          <ol className="mt-5 flex-1 list-decimal space-y-1.5 pl-5 text-[15px] text-desk-ink/70">
            <li>Desk for Mac installs it: plug in your iPhone and click Put Desk on my iPhone.</li>
            <li>
              On the iPhone: Settings › General › VPN & Device Management › trust your Apple ID.
            </li>
            <li>Desk for Mac renews it every week and installs updates on its own.</li>
          </ol>
          <a
            href={IPA_URL}
            className="mt-7 inline-flex h-12 items-center justify-center gap-2 rounded-full bg-desk-ink/5 px-6 text-base font-semibold text-desk-ink transition hover:bg-desk-ink/10"
          >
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
    <div className="relative bg-desk-orange text-white">
      <a
        href="#pricing"
        className="mx-auto flex min-h-11 max-w-6xl items-center justify-center gap-2 px-12 py-2.5 text-center text-[15px] font-semibold"
      >
        <Tag className="h-4 w-4 shrink-0" aria-hidden />
        <span>
          {PROMO.label}: {PROMO.percent}% off Desk Unlimited, monthly and yearly. No code needed.
          Ends {PROMO.endsText}.
        </span>
        <span className="hidden underline underline-offset-4 sm:inline">See prices</span>
      </a>
      <button
        onClick={() => setHidden(true)}
        aria-label="Hide sale banner"
        className="absolute right-1 top-1/2 flex h-11 w-11 -translate-y-1/2 items-center justify-center"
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
    "Geek Squad AI IT partner",
    "Full keyboard, trackpad and dictation",
  ];
  return (
    <section id="pricing" className="mx-auto max-w-6xl px-5 py-16">
      <div className="max-w-2xl">
        <h2 className="text-[34px] font-bold tracking-tight sm:text-[44px]">Simple pricing</h2>
        <p className="mt-3 text-[17px] leading-relaxed text-desk-ink/60">
          Try everything free for 4 days, no card needed. Then pick a plan. One plan covers every
          iPhone, iPad and Mac you own.
        </p>
      </div>
      <div className="mt-6 inline-flex items-center gap-2 rounded-full bg-desk-teal/10 px-4 py-2 text-[15px] font-semibold text-desk-teal">
        <InfinityIcon className="h-5 w-5" aria-hidden />
        Unlimited devices on every plan
      </div>
      <div className="mt-8 grid gap-4 md:grid-cols-3">
        {plans.map((p) => {
          const discounted = onSale && p.sub;
          return (
            <div
              key={p.name}
              className={`relative flex flex-col rounded-[28px] bg-white p-7 ${p.badge ? "ring-2 ring-desk-ink" : ""}`}
            >
              {p.badge && (
                <span className="absolute -top-3 left-7 rounded-full bg-desk-ink px-3 py-1 text-[13px] font-bold text-white">
                  {p.badge}
                </span>
              )}
              <h3 className="text-[19px] font-semibold">{p.name}</h3>
              <div className="mt-4 flex items-baseline gap-2">
                {discounted && (
                  <span className="text-[19px] text-desk-ink/40 line-through">
                    {money(p.cents)}
                  </span>
                )}
                <span className="text-[40px] font-bold tracking-tight">
                  {money(discounted ? sale(p.cents) : p.cents)}
                </span>
                <span className="text-[15px] text-desk-ink/50">/ {p.unit}</span>
              </div>
              {discounted && (
                <p className="mt-1 text-[15px] font-semibold text-desk-orange">
                  {PROMO.label}: {PROMO.percent}% off your first {p.unit}
                </p>
              )}
              <p className="mt-3 text-[15px] leading-relaxed text-desk-ink/60">{p.note}</p>
              <ul className="mt-6 space-y-2.5 text-[15px]">
                {perks.map((perk) => (
                  <li key={perk} className="flex items-start gap-2.5">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-desk-teal" aria-hidden />
                    {perk}
                  </li>
                ))}
              </ul>
              <a
                href="#download"
                className={`mt-8 inline-flex min-h-12 items-center justify-center rounded-full px-6 text-[16px] font-semibold ${p.badge ? "bg-desk-ink text-white" : "bg-desk-ink/5 text-desk-ink"}`}
              >
                {p.sub ? "Start free trial" : "Get the app"}
              </a>
            </div>
          );
        })}
      </div>
      <p className="mt-6 text-[14px] text-desk-ink/50">
        Buy in the Desk app on your iPhone. Payments are handled securely by Stripe. Cancel any time
        in the app under Your plan.
      </p>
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
      "No. The picture and your input go directly between your iPhone and your Mac, encrypted end to end with keys created when you pair. The Desk server only helps you look up a Mac by its Desk ID and runs Geek Squad.",
    ],
    [
      "What can Geek Squad do on my Mac?",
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
    <section id="faq" className="mx-auto max-w-3xl px-5 py-16">
      <h2 className="text-[34px] font-bold tracking-tight sm:text-[44px]">Questions</h2>
      <div className="mt-8 divide-y divide-black/5 rounded-[28px] bg-white px-6">
        {faqs.map(([q, a]) => (
          <details key={q} className="group py-5">
            <summary className="flex min-h-11 cursor-pointer list-none items-center justify-between text-[17px] font-semibold">
              {q}
              <span className="ml-4 text-desk-ink/40 transition group-open:rotate-45">+</span>
            </summary>
            <p className="mt-2 text-[15px] leading-relaxed text-desk-ink/60">{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}

function Footer() {
  return (
    <footer className="mx-auto flex max-w-6xl flex-col items-center justify-between gap-4 px-5 py-12 text-[14px] text-desk-ink/50 sm:flex-row">
      <div className="flex items-center gap-2.5">
        <Logo className="h-6 w-6" />
        <span className="font-semibold text-desk-ink/70">Desk</span>
        <span>· Your Mac, in your hands.</span>
      </div>
      <div className="flex gap-6">
        <a href="#download" className="hover:text-desk-ink">
          Download
        </a>
        <a href="#faq" className="hover:text-desk-ink">
          FAQ
        </a>
      </div>
    </footer>
  );
}
