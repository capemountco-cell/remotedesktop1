import { createFileRoute } from "@tanstack/react-router";
import { useRef, useState, type ReactNode } from "react";
import {
  Apple,
  ArrowDownToLine,
  ArrowRight,
  Check,
  Globe,
  Keyboard,
  Laptop,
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

/* ---------- Design primitives: warm light page, near-black hero band ---------- */

const WRAP = "mx-auto max-w-6xl px-5 sm:px-8";
const CARD = "rounded-[20px] border border-d-line bg-white";
const H2 =
  "text-[40px] font-medium leading-[1.05] tracking-[-0.03em] text-d-ink sm:text-[56px]";
const INTRO = "text-[18px] leading-[1.6] text-d-sub sm:text-[20px]";
const BTN_PRIMARY =
  "inline-flex min-h-12 items-center justify-center gap-2 rounded-[12px] bg-d-ink px-6 text-[16px] font-medium text-white transition hover:bg-black";
const BTN_SECONDARY =
  "inline-flex min-h-12 items-center justify-center gap-2 rounded-[12px] border border-d-line bg-white px-6 text-[16px] font-medium text-d-ink transition hover:border-[#d6d5cf]";
const ICON_TILE =
  "flex h-11 w-11 shrink-0 items-center justify-center rounded-[12px] bg-d-tile text-d-ink";

function Index() {
  return (
    <div className="min-h-screen bg-d-bg text-d-ink antialiased">
      <PromoBanner />
      <Hero />
      <main>
        <Tour />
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

function Logo({ className = "h-10 w-10" }: { className?: string }) {
  return <img src="/desk-icon.png" alt="" className={`${className} rounded-[24%]`} />;
}

function Wordmark({ className = "" }: { className?: string }) {
  return (
    <span className={`text-[17px] font-medium uppercase tracking-[0.12em] ${className}`}>
      Desk
    </span>
  );
}

/** A real Desk screenshot in a light frame. Screens are 600x1236 webp in /public/screens. */
function Shot({
  src,
  alt,
  className = "w-[260px]",
  eager = false,
}: {
  src: string;
  alt: string;
  className?: string;
  eager?: boolean;
}) {
  return (
    <div
      className={`shrink-0 rounded-[30px] border-[10px] border-[#f2f2f2] bg-[#f2f2f2] shadow-[0_30px_70px_-25px_rgba(0,0,0,0.55)] ${className}`}
    >
      <img
        src={`/screens/${src}.webp`}
        alt={alt}
        width={600}
        height={1236}
        loading={eager ? "eager" : "lazy"}
        fetchPriority={eager ? "high" : "auto"}
        decoding="async"
        className="block h-auto w-full rounded-[20px] bg-[#0E0E0F]"
      />
    </div>
  );
}

/* ---------- Sale bar ---------- */

function PromoBanner() {
  const [hidden, setHidden] = useState(false);
  if (hidden || !promoActive()) return null;
  return (
    <div className="relative border-b border-white/[0.08] bg-[#0c0c0d] text-[#b4b4b9]">
      <a
        href="#pricing"
        className="mx-auto flex min-h-11 max-w-6xl items-center justify-center gap-2.5 px-12 py-2.5 text-center text-[13px] leading-snug"
      >
        <span aria-hidden className="status-dot text-d-green" />
        <span>
          <span className="font-medium text-white">{PROMO.label}:</span> {PROMO.percent}% off
          Desk Unlimited, monthly and yearly. No code needed. Ends {PROMO.endsText}.
        </span>
        <span className="hidden text-white underline decoration-white/30 underline-offset-4 sm:inline">
          See prices
        </span>
      </a>
      <button
        onClick={() => setHidden(true)}
        aria-label="Hide sale banner"
        className="absolute right-1 top-1/2 flex h-11 w-11 -translate-y-1/2 items-center justify-center text-[#9a9aa0] transition hover:text-white"
      >
        <X className="h-4 w-4" />
      </button>
    </div>
  );
}

/* ---------- Hero (dark band) ---------- */

function Header() {
  const links = [
    ["Features", "#features"],
    ["How it works", "#how"],
    ["Emma", "#emma"],
    ["Pricing", "#pricing"],
    ["FAQ", "#faq"],
  ];
  return (
    <header className={`${WRAP} flex h-[88px] items-center justify-between gap-6`}>
      <a href="#" className="flex items-center gap-3 text-white" aria-label="Desk home">
        <Logo />
        <Wordmark />
      </a>
      <nav aria-label="Main" className="hidden items-center gap-8 text-[15px] text-[#9a9aa0] md:flex">
        {links.map(([label, href]) => (
          <a key={href} href={href} className="transition hover:text-white">
            {label}
          </a>
        ))}
      </nav>
      <a
        href="#download"
        className="inline-flex h-11 items-center rounded-[12px] bg-white px-5 text-[16px] font-medium text-d-ink transition hover:bg-[#ececec]"
      >
        Get Desk
      </a>
    </header>
  );
}

function Hero() {
  return (
    <div
      className="text-white"
      style={{
        // Dark band with a subtle top-to-bottom gradient; the last 150px are the light page so
        // the screenshot below bleeds off the bottom of the band.
        background:
          "linear-gradient(to bottom, var(--d-night-top) 0, var(--d-night) calc(100% - 150px), var(--d-bg) calc(100% - 150px))",
      }}
    >
      <Header />
      <section className={`${WRAP} grid gap-14 pt-10 md:pt-16 lg:grid-cols-[1fr_auto] lg:gap-16`}>
        <div className="lg:pb-[260px] lg:pt-10">
          <a
            href="#emma"
            className="inline-flex min-h-11 items-center gap-2 rounded-[8px] border border-white/25 px-4 text-[16px] text-white transition hover:border-white/50"
          >
            New · Emma, your AI Mac tech
            <ArrowRight className="h-4 w-4" aria-hidden />
          </a>
          <h1 className="mt-8 text-[52px] font-medium leading-[1.02] tracking-[-0.03em] sm:text-[76px]">
            Your Mac, <br className="hidden sm:block" />
            in your hands
          </h1>
          <p className="mt-7 max-w-[580px] text-[19px] leading-[1.6] text-[#9a9aa0] sm:text-[20px]">
            Desk turns your iPhone into a full remote desktop for your Mac — the screen on top, a
            real trackpad and Mac keyboard below. When something breaks, an AI IT partner fixes it
            with you.
          </p>
          <div className="mt-10 flex flex-col gap-3 sm:flex-row">
            <a
              href="#download"
              className="inline-flex h-14 w-full items-center justify-center rounded-[12px] bg-white px-8 text-[18px] font-medium text-d-ink transition hover:bg-[#ececec] sm:w-auto"
            >
              Get Desk free
            </a>
            <a
              href="#how"
              className="inline-flex h-14 w-full items-center justify-center rounded-[12px] border border-white/25 px-8 text-[18px] font-medium text-white transition hover:border-white/50 sm:w-auto"
            >
              See how it works
            </a>
          </div>
        </div>
        <div className="flex justify-center lg:items-end">
          <Shot
            src="session"
            eager
            className="w-[300px] sm:w-[340px]"
            alt="Desk on iPhone: a Mac's Chrome window on top, the Mac's apps in a row, shortcut keys and a large trackpad below"
          />
        </div>
      </section>
    </div>
  );
}

/* ---------- Feature carousel ---------- */

const slides: { src: string; title: string; note: string; alt: string }[] = [
  {
    src: "home",
    title: "Your Macs, one tap away",
    note: "See free minutes and Emma messages left, and connect to any Mac in a tap.",
    alt: "Desk home screen: Your Macs, with free minutes left today, Emma messages left, and a paired MacBook with a Connect button",
  },
  {
    src: "session",
    title: "A real trackpad",
    note: "The Mac's screen on top, a full trackpad below. Two-finger scroll, right-click, drag.",
    alt: "A Desk session: the Mac's screen on top, shortcut keys and a large trackpad below",
  },
  {
    src: "keyboard",
    title: "A real Mac keyboard",
    note: "esc, ⌘, ⌥, arrows and fn, right where you expect them.",
    alt: "Desk's full Mac keyboard on iPhone, with esc, tab, control, option, command and arrow keys",
  },
  {
    src: "voice",
    title: "Talk to your Mac",
    note: "Say “Open Safari” or “New tab” and Desk does it. Desk knows which app is in front.",
    alt: "Smart voice mode: Desk is listening and knows Notes is in front with a text box selected",
  },
  {
    src: "voice-type",
    title: "Or just dictate",
    note: "Talk, then pause. Desk types it on your Mac. “Scratch that” takes it back.",
    alt: "Type only voice mode: talk, then pause, and Desk types it on the Mac",
  },
  {
    src: "settings",
    title: "Quick actions",
    note: "Lock, sleep, wake the display or swap the clipboard without touching the Mac.",
    alt: "Session settings: lock, display off, wake display, send and get clipboard, sleep Mac, picture quality and settings",
  },
];

// Matches the scroller's inline padding so snapped slides line up with the page column.
const EDGE = "max(1.25rem, calc((100vw - 72rem) / 2 + 2rem))";

function Tour() {
  const scroller = useRef<HTMLDivElement>(null);
  const [current, setCurrent] = useState(0);

  const slideEls = () =>
    Array.from(scroller.current?.children ?? []) as HTMLElement[];

  const onScroll = () => {
    const el = scroller.current;
    const items = slideEls();
    const first = items[0];
    if (!el || !first) return;
    if (el.scrollLeft >= el.scrollWidth - el.clientWidth - 4) {
      setCurrent(items.length - 1);
      return;
    }
    const pad = first.offsetLeft;
    let best = 0;
    let bestDist = Infinity;
    items.forEach((item, i) => {
      const d = Math.abs(item.offsetLeft - pad - el.scrollLeft);
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    });
    setCurrent(best);
  };

  const goTo = (i: number) => {
    const el = scroller.current;
    const items = slideEls();
    const first = items[0];
    const target = items[i];
    if (!el || !first || !target) return;
    el.scrollTo({ left: target.offsetLeft - first.offsetLeft, behavior: "smooth" });
  };

  return (
    <section id="tour" className="pb-24 pt-20 sm:pb-32 sm:pt-28" aria-roledescription="carousel">
      <div className={WRAP}>
        <h2 className={`max-w-3xl ${H2}`}>See it on your iPhone</h2>
        <p className={`mt-5 max-w-xl ${INTRO}`}>
          The Mac's screen, a trackpad and a full keyboard, sized for one hand.
        </p>
      </div>
      <div
        ref={scroller}
        onScroll={onScroll}
        className="no-scrollbar relative mt-14 flex snap-x snap-mandatory gap-4 overflow-x-auto sm:gap-6"
        style={{ paddingInline: EDGE, scrollPaddingInline: EDGE }}
        tabIndex={0}
        aria-label="Desk features, scroll sideways for more"
      >
        {slides.map((s, i) => (
          <figure
            key={s.src}
            className="w-[calc(100vw-3.5rem)] max-w-[600px] shrink-0 snap-start"
            aria-label={`${i + 1} of ${slides.length}: ${s.title}`}
          >
            <figcaption className="px-2 text-center">
              <div className="flex items-center justify-center gap-3 text-[22px] font-medium tracking-[-0.01em] text-d-ink">
                <span aria-hidden className="h-2.5 w-2.5 rounded-full bg-d-ink" />
                {s.title}
              </div>
              <p className="mx-auto mt-3 max-w-[400px] text-[17px] leading-[1.55] text-d-sub">
                {s.note}
              </p>
            </figcaption>
            <div className="relative mt-9 h-[520px] overflow-hidden rounded-[32px] bg-d-well sm:h-[580px]">
              <img
                src={`/screens/${s.src}.webp`}
                alt={s.alt}
                width={600}
                height={1236}
                loading="lazy"
                decoding="async"
                className="absolute left-1/2 top-12 w-[74%] max-w-[300px] -translate-x-1/2 rounded-[28px] shadow-[0_20px_50px_-20px_rgba(0,0,0,0.35)]"
              />
              <div
                aria-hidden
                className="absolute inset-x-0 top-0 h-16 bg-gradient-to-b from-white/80 to-transparent"
              />
              <div
                aria-hidden
                className="absolute inset-x-0 bottom-0 h-24 bg-gradient-to-t from-white/90 to-transparent"
              />
            </div>
          </figure>
        ))}
      </div>
      <div className="mt-8 flex justify-center gap-1">
        {slides.map((s, i) => (
          <button
            key={s.src}
            onClick={() => goTo(i)}
            aria-label={`Show slide ${i + 1}: ${s.title}`}
            aria-current={i === current ? "true" : undefined}
            className="flex h-11 w-7 items-center justify-center"
          >
            <span
              className={`block h-2 rounded-full transition-all ${
                i === current ? "w-5 bg-d-ink" : "w-2 bg-[#c9c8c2]"
              }`}
            />
          </button>
        ))}
      </div>
    </section>
  );
}

/* ---------- Features list ---------- */

const features = [
  {
    icon: MonitorSmartphone,
    title: "Built for your iPhone",
    body: "Screen on top, trackpad below — designed around one hand, including the iPhone Fold. Rotate for a full-screen Mac.",
  },
  {
    icon: Keyboard,
    title: "Real keyboard support",
    body: "A full Mac keyboard on screen, or pair a hardware keyboard: your layout, shortcuts and key repeat work like it's plugged in.",
  },
  {
    icon: Laptop,
    title: "No monitor needed",
    body: "Desk adds a virtual display sized for your phone, so a Mac mini with no screen still gives you a full desktop.",
  },
  {
    icon: Moon,
    title: "Sleep and wake from your phone",
    body: "Done for the day? Tap Sleep. Back later? Wake it, then type your password with the Desk keyboard.",
  },
  {
    icon: ShieldCheck,
    title: "Private by design",
    body: "Your screen goes straight from Mac to iPhone, end-to-end encrypted. Pairing needs the code shown on your Mac.",
  },
  {
    icon: Globe,
    title: "From anywhere",
    body: "At home over Wi-Fi, anywhere else with Tailscale. Find any of your Macs by its 9-digit Desk ID.",
  },
];

function SectionHead({
  title,
  intro,
  className = "",
}: {
  title: ReactNode;
  intro?: ReactNode;
  className?: string;
}) {
  return (
    <div className={`max-w-[960px] ${className}`}>
      <h2 className={H2}>{title}</h2>
      {intro && <p className={`mt-5 max-w-2xl ${INTRO}`}>{intro}</p>}
    </div>
  );
}

function Features() {
  return (
    <section id="features" className={`${WRAP} pb-24 sm:pb-32`}>
      <SectionHead
        title="Everything you'd do at your desk"
        intro="From the couch, the train or the other side of the world."
      />
      <div className="mt-12 grid gap-3 md:grid-cols-3 md:gap-4">
        {features.map((f) => (
          <div key={f.title} className={`${CARD} p-6`}>
            <div className="flex items-center gap-4">
              <span className={ICON_TILE}>
                <f.icon className="h-5 w-5" strokeWidth={1.75} aria-hidden />
              </span>
              <h3 className="text-[17px] font-medium tracking-[-0.01em]">{f.title}</h3>
            </div>
            <p className="mt-4 text-[15px] leading-[1.6] text-d-sub">{f.body}</p>
          </div>
        ))}
      </div>
    </section>
  );
}

/* ---------- Steps ---------- */

function Steps() {
  const steps = [
    {
      title: "Open Desk for Mac and start sharing your Mac.",
      body: "Give Desk Screen Recording and Accessibility permissions, and leave your Mac awake and signed in.",
    },
    {
      title: "Scan one code to pair on Wi-Fi.",
      body: "Scan the QR code on your Mac with Desk on your iPhone, or type the Desk ID and 6-digit pairing code.",
    },
    {
      title: "Add Tailscale and take it anywhere.",
      body: "Connect both devices to your own Tailscale network. Desk finds your Mac's Tailscale address by itself.",
    },
  ];
  return (
    <section id="how" className={`${WRAP} scroll-mt-4 pb-24 sm:pb-32`}>
      <SectionHead
        title="Set up in two minutes"
        intro="Install Desk on your Mac, pair your iPhone once, and you're in."
      />
      <ol className="mt-12 grid gap-3 md:grid-cols-3 md:gap-4">
        {steps.map((s, i) => (
          <li key={i} className={`${CARD} p-7`}>
            <span className="flex h-9 w-9 items-center justify-center rounded-full bg-d-ink text-[15px] font-medium text-white">
              {i + 1}
            </span>
            <h3 className="mt-6 text-[20px] font-medium leading-snug tracking-[-0.015em]">
              {s.title}
            </h3>
            <p className="mt-3 text-[15px] leading-[1.6] text-d-sub">{s.body}</p>
          </li>
        ))}
      </ol>
    </section>
  );
}

/* ---------- Emma (dark band, like the hero) ---------- */

function Emma() {
  const points = [
    "Diagnoses slow Macs, Wi-Fi, disk space, crashes, printers",
    "Talks you through it out loud, hands-free",
    "You approve every change. Admin steps ask for the Mac's password",
  ];
  return (
    <section
      id="emma"
      className="overflow-hidden text-white"
      style={{ background: "linear-gradient(to bottom, var(--d-night-top), var(--d-night))" }}
    >
      <div className={`${WRAP} grid items-center gap-14 py-24 sm:py-32 lg:grid-cols-2`}>
        <div>
          <span className="inline-flex min-h-10 items-center rounded-[8px] border border-white/25 px-4 text-[15px]">
            Emma · AI Mac tech
          </span>
          <h2 className="mt-8 text-[40px] font-medium leading-[1.05] tracking-[-0.03em] sm:text-[56px]">
            An IT partner that works on your Mac with you
          </h2>
          <p className="mt-6 text-[18px] leading-[1.6] text-[#9a9aa0] sm:text-[19px]">
            Describe the problem. Emma looks at your Mac's screen and system, runs safe diagnostics,
            explains what it finds and proposes fixes. Nothing that changes your Mac runs until you
            tap Run — and dangerous commands are always blocked.
          </p>
          <ul className="mt-8 space-y-4 text-[16px] text-white/90">
            {points.map((t) => (
              <li key={t} className="flex items-start gap-3.5">
                <Check className="mt-0.5 h-5 w-5 shrink-0 text-d-green" aria-hidden />
                {t}
              </li>
            ))}
          </ul>
        </div>
        <div
          className="no-scrollbar -mx-5 flex snap-x snap-mandatory gap-4 overflow-x-auto px-5 pb-4 sm:-mx-8 sm:px-8 lg:relative lg:mx-0 lg:block lg:h-[640px] lg:overflow-visible lg:px-0"
          tabIndex={0}
          aria-label="Emma screens, scroll sideways for more"
        >
          <Shot
            src="emma"
            alt="Emma's welcome screen: Hi, I'm Emma, with a voice call button and common issues like a slow Mac or Wi-Fi dropping"
            className="w-[230px] snap-center lg:absolute lg:left-0 lg:top-12 lg:w-[230px] lg:-rotate-3"
          />
          <Shot
            src="emma-chat"
            alt="Emma chat: My Mac is running slow. Emma reads the Mac's memory and CPU and runs two checks"
            className="w-[230px] snap-center lg:absolute lg:left-1/2 lg:top-0 lg:z-10 lg:w-[260px] lg:-translate-x-1/2"
          />
          <Shot
            src="emma-call"
            alt="A live voice call with Emma: Hi, I'm Emma. What's going on with it?"
            className="w-[230px] snap-center lg:absolute lg:right-0 lg:top-12 lg:w-[230px] lg:rotate-3"
          />
        </div>
      </div>
    </section>
  );
}

/* ---------- Pricing ---------- */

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
    <section id="pricing" className={`${WRAP} py-24 sm:py-32`}>
      <SectionHead
        title="Simple pricing, free for 4 days"
        intro="Try everything free for 4 days, no card needed. Then pick a plan. One plan covers every iPhone, iPad and Mac you own."
      />
      <div className="mt-12 grid gap-3 md:grid-cols-3 md:gap-4">
        {plans.map((p) => {
          const discounted = onSale && p.sub;
          const dark = Boolean(p.badge);
          const sub = dark ? "text-white/65" : "text-d-sub";
          return (
            <div
              key={p.name}
              className={`relative flex flex-col rounded-[20px] p-7 ${
                dark
                  ? "bg-d-ink text-white shadow-[0_30px_60px_-30px_rgba(0,0,0,0.5)]"
                  : "border border-d-line bg-white"
              }`}
            >
              <div className="flex items-center justify-between gap-3">
                <h3 className="text-[17px] font-medium">{p.name}</h3>
                {p.badge && (
                  <span className="rounded-full bg-white px-2.5 py-1 text-[12px] font-medium text-d-ink">
                    {p.badge}
                  </span>
                )}
              </div>
              <div className="mt-6 flex flex-wrap items-baseline gap-x-2 gap-y-1">
                {discounted && (
                  <span className={`text-[17px] line-through ${sub}`}>{money(p.cents)}</span>
                )}
                <span className="text-[48px] font-medium leading-none tracking-[-0.035em]">
                  {money(discounted ? sale(p.cents) : p.cents)}
                </span>
                <span className={`text-[15px] ${sub}`}>/ {p.unit}</span>
              </div>
              {discounted && (
                <p
                  className={`mt-3 text-[14px] font-medium ${dark ? "text-d-green" : "text-d-green-ink"}`}
                >
                  {PROMO.label}: {PROMO.percent}% off your first {p.unit}
                </p>
              )}
              <p className={`mt-3 text-[14px] leading-relaxed ${sub}`}>{p.note}</p>
              <ul
                className={`mt-6 space-y-3 border-t pt-6 text-[15px] ${
                  dark ? "border-white/15" : "border-d-line"
                }`}
              >
                {perks.map((perk) => (
                  <li key={perk} className="flex items-start gap-2.5">
                    <Check
                      className={`mt-0.5 h-4 w-4 shrink-0 ${dark ? "text-d-green" : "text-d-ink"}`}
                      aria-hidden
                    />
                    {perk}
                  </li>
                ))}
              </ul>
              <a
                href="#download"
                className={`mt-8 ${
                  dark
                    ? "inline-flex min-h-12 items-center justify-center rounded-[12px] bg-white px-6 text-[16px] font-medium text-d-ink transition hover:bg-[#ececec]"
                    : BTN_SECONDARY
                }`}
              >
                {p.sub ? "Start free trial" : "Get the app"}
              </a>
            </div>
          );
        })}
      </div>
      <p className="mt-6 text-[14px] leading-relaxed text-d-sub">
        Unlimited devices on every plan. Buy in the Desk app on your iPhone. Payments are handled
        securely by Stripe. Cancel any time in the app under Your plan.
      </p>
    </section>
  );
}

/* ---------- Download ---------- */

function Download() {
  const steps =
    "mt-5 flex-1 list-decimal space-y-2 pl-5 text-[15px] leading-[1.6] text-d-sub marker:text-d-ink";
  return (
    <section id="download" className={`${WRAP} pb-24 sm:pb-32`}>
      <SectionHead
        title="Get Desk. One app does the rest"
        intro="Download one app for your Mac. It puts Desk on your iPhone for you, and keeps it up to date."
      />
      <div className="mt-12 grid gap-3 md:grid-cols-2 md:gap-4">
        <div className={`${CARD} flex flex-col p-7`}>
          <span className={ICON_TILE}>
            <Apple className="h-5 w-5" strokeWidth={1.75} aria-hidden />
          </span>
          <h3 className="mt-5 text-[22px] font-medium tracking-[-0.02em]">Desk for Mac</h3>
          <p className="mt-1.5 text-[14px] text-d-sub">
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
          <a href={DMG_URL} className={`${BTN_PRIMARY.replace("px-6", "px-4")} mt-7`}>
            <ArrowDownToLine className="h-4 w-4" aria-hidden /> Download for Mac (.dmg)
          </a>
        </div>
        <div className={`${CARD} flex flex-col p-7`}>
          <span className={ICON_TILE}>
            <Smartphone className="h-5 w-5" strokeWidth={1.75} aria-hidden />
          </span>
          <h3 className="mt-5 text-[22px] font-medium tracking-[-0.02em]">Desk for iPhone</h3>
          <p className="mt-1.5 text-[14px] text-d-sub">iOS 17 or later · iPhone and iPad</p>
          <ol className={steps}>
            <li>Desk for Mac installs it: plug in your iPhone and click Put Desk on my iPhone.</li>
            <li>
              On the iPhone: Settings › General › VPN & Device Management › trust your Apple ID.
            </li>
            <li>Desk for Mac renews it every week and installs updates on its own.</li>
          </ol>
          <a href={IPA_URL} className={`${BTN_SECONDARY.replace("px-6", "px-4")} mt-7`}>
            <ArrowDownToLine className="h-4 w-4" aria-hidden /> Or download the .ipa yourself
          </a>
        </div>
      </div>
    </section>
  );
}

/* ---------- FAQ ---------- */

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
    <section id="faq" className="mx-auto max-w-3xl px-5 pb-24 sm:px-8 sm:pb-32">
      <SectionHead title="Questions, answered" />
      <div className={`${CARD} mt-10 divide-y divide-d-line px-6`}>
        {faqs.map(([q, a]) => (
          <details key={q} className="group py-4">
            <summary className="flex min-h-11 cursor-pointer list-none items-center justify-between text-[17px] font-medium text-d-ink [&::-webkit-details-marker]:hidden">
              {q}
              <span
                aria-hidden
                className="ml-4 flex h-8 w-8 shrink-0 items-center justify-center rounded-[10px] bg-d-tile text-[18px] text-d-ink transition group-open:rotate-45"
              >
                +
              </span>
            </summary>
            <p className="mt-2 pb-1 text-[15px] leading-[1.6] text-d-sub">{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}

/* ---------- Footer ---------- */

function Footer() {
  return (
    <footer className="border-t border-d-line">
      <div
        className={`${WRAP} flex flex-col items-center justify-between gap-4 py-10 text-[14px] text-d-sub sm:flex-row`}
      >
        <div className="flex items-center gap-3">
          <Logo className="h-7 w-7" />
          <Wordmark className="text-[15px] text-d-ink" />
          <span>· Your Mac, in your hands.</span>
        </div>
        <div className="flex gap-6">
          <a href="#download" className="flex min-h-11 items-center hover:text-d-ink">
            Download
          </a>
          <a href="#faq" className="flex min-h-11 items-center hover:text-d-ink">
            FAQ
          </a>
        </div>
      </div>
    </footer>
  );
}
