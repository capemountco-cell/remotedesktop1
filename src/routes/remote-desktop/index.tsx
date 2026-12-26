import { createFileRoute } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import {
  CARD,
  Crumbs,
  CtaBand,
  Eyebrow,
  FaqList,
  GetDeskCta,
  H1,
  H2,
  Muted,
  PROSE,
  TRUST_LINE,
} from "@/components/site/ui";
import { USE_CASES } from "@/content/useCases";
import { absUrl, breadcrumbSchema, faqSchema, pageHead, type Faq } from "@/lib/seo";

const PATH = "/remote-desktop";
const CRUMBS = [
  { name: "Home", path: "/" },
  { name: "Remote desktop", path: PATH },
];

/**
 * The site's pillar page for the head term "remote desktop": what it is, how it works, and why a
 * phone makes a good remote desktop device. Every use-case page links back here and it links to all of them.
 */
const HOW_IT_WORKS = [
  {
    title: "Your Mac shares its screen",
    body: "Desk for Mac runs in the menu bar. With your permission it captures the screen and sends it to your paired iPhone, encrypted end to end.",
  },
  {
    title: "Your iPhone shows it",
    body: "The Mac's screen appears on your iPhone. Desk can add an iPhone-sized display to the Mac so windows are laid out for your phone.",
  },
  {
    title: "You control it",
    body: "Your taps, trackpad moves, typing and voice commands go back to the Mac, which acts on them as if a mouse and keyboard were plugged in.",
  },
];

const PHONE_REASONS = [
  [
    "Always with you",
    "No laptop to carry: the remote desktop device is the phone already in your pocket.",
  ],
  [
    "A trackpad under your thumb",
    "The bottom half of the iPhone is a trackpad, and tapping the Mac's screen clicks exactly there.",
  ],
  [
    "Real Mac keys",
    "⌘, ⌥, ⌃, Esc, arrows and a full Mac keyboard, plus a shortcut row for ⌘C, ⌘V and ⌘Z.",
  ],
  [
    "A display that fits",
    "An iPhone-sized virtual display, pinch to zoom, and landscape for the full picture.",
  ],
  [
    "Your voice",
    "Say \u201copen Safari\u201d or dictate a paragraph and Desk types it on the Mac.",
  ],
  [
    "Power from afar",
    "Keep the Mac awake, even with a MacBook lid closed on power, and sleep, lock or wake it from your phone.",
  ],
] as const;

const COMPARE: { what: string; screen: string; desk: string }[] = [
  { what: "Made for", screen: "Mac to Mac", desk: "iPhone and iPad to Mac" },
  {
    what: "Pointer on a phone",
    screen: "Needs a separate VNC app",
    desk: "Built-in trackpad and tap to click",
  },
  {
    what: "Mac keys on a phone",
    screen: "Depends on the VNC app",
    desk: "Full Mac keyboard and shortcut row",
  },
  { what: "Phone-sized display", screen: "No", desk: "Yes, an iPhone-sized virtual display" },
  {
    what: "Away from home",
    screen: "VPN or extra setup",
    desk: "Tailscale on both devices, no port forwarding",
  },
  { what: "Voice control and AI help", screen: "No", desk: "Voice commands, dictation and Emma" },
];

const HUB_FAQS: Faq[] = [
  {
    q: "What is remote desktop?",
    a: "Remote desktop is software that shows a computer's screen on another device, like your phone, and sends your clicks and typing back, so you can use the computer as if you were sitting in front of it.",
  },
  {
    q: "Can I use my iPhone as a remote desktop?",
    a: "Yes. With Desk, your iPhone shows your Mac's screen and controls it with a trackpad, a full Mac keyboard and your voice. Install Desk for Mac, let it put Desk on your iPhone, and pair with one QR code.",
  },
  {
    q: "Is remote desktop safe?",
    a: "It is when the connection is encrypted and only your devices can connect. Desk sends the picture straight between your iPhone and your Mac, encrypted end to end, and pairing needs the code shown on your Mac.",
  },
  {
    q: "Do I need the same Wi-Fi for remote desktop?",
    a: "Not with Desk. On the same Wi-Fi it finds your Mac automatically; anywhere else, install Tailscale on both devices and it connects through your private Tailscale network.",
  },
  {
    q: "Is there a free remote desktop app for Mac?",
    a: "Yes. Desk is free for 30 minutes of remote control and 10 Emma messages a day, with no card needed. Desk Unlimited is $4.99 a month or $29.99 a year.",
  },
  {
    q: "Does Desk work with Windows or Android?",
    a: "No. Desk connects iPhones and iPads (iOS 17 or later) to Macs (macOS 14 Sonoma or later).",
  },
];

export const Route = createFileRoute("/remote-desktop/")({
  head: () =>
    pageHead({
      title: "Remote Desktop for Mac on Your iPhone & iPad | Desk",
      description:
        "Remote desktop, explained: what it is, how it works and how to use your iPhone or iPad as a remote desktop for your Mac. Free plan, 2-minute setup.",
      path: PATH,
      schema: [
        breadcrumbSchema(CRUMBS),
        faqSchema(HUB_FAQS),
        {
          "@context": "https://schema.org",
          "@type": "ItemList",
          name: "Remote desktop for Mac use cases",
          itemListElement: USE_CASES.map((u, i) => ({
            "@type": "ListItem",
            position: i + 1,
            name: u.h1,
            url: absUrl(`/remote-desktop/${u.slug}`),
          })),
        },
      ],
    }),
  component: Hub,
});

function Hub() {
  return (
    <PageShell>
      <section className="mx-auto max-w-6xl px-5 pb-12 pt-10 md:pt-16">
        <Crumbs items={CRUMBS} />
        <h1 className={`mt-6 max-w-3xl ${H1}`}>
          Remote desktop for your Mac. <Muted>On the phone in your pocket.</Muted>
        </h1>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>
          Remote desktop lets you see and control a computer from another device. Desk makes your
          iPhone or iPad that device for your Mac: the Mac&rsquo;s screen on top, a real trackpad
          and Mac keyboard below, and your voice for everything else.
        </p>
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
      </section>

      <section className="mx-auto max-w-6xl px-5 pb-16">
        <Eyebrow>What is remote desktop?</Eyebrow>
        <h2 className={`mt-4 max-w-3xl ${H2}`}>
          Your Mac does the work. <Muted>Your iPhone is the window.</Muted>
        </h2>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>
          A remote desktop app streams the picture of a computer&rsquo;s screen to another device
          and sends your input back. Nothing is copied to your phone and no apps run on it: you are
          simply using your Mac from somewhere else. Here is how Desk does it.
        </p>
        <ol className="mt-8 grid gap-3 md:grid-cols-3">
          {HOW_IT_WORKS.map((s, i) => (
            <li key={s.title} className={`${CARD} p-7`}>
              <span className="font-mono text-[12px] text-g-ter">
                {String(i + 1).padStart(2, "0")} / 03
              </span>
              <h3 className="mt-5 text-[19px] font-light tracking-[-0.02em]">{s.title}</h3>
              <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{s.body}</p>
            </li>
          ))}
        </ol>
        <p className="mt-6 text-[14.5px] text-g-sub">
          More detail:{" "}
          <a
            href="/guides/what-is-remote-desktop"
            className="text-g-text underline-offset-4 hover:underline"
          >
            what is remote desktop?
          </a>{" "}
          and{" "}
          <a href="/how-it-works" className="text-g-text underline-offset-4 hover:underline">
            how Desk works
          </a>
          .
        </p>
      </section>

      <section className="border-y border-white/[0.05] bg-g-alt">
        <div className="mx-auto max-w-6xl px-5 py-16">
          <Eyebrow>Your iPhone as a remote desktop</Eyebrow>
          <h2 className={`mt-4 max-w-3xl ${H2}`}>
            Why a phone makes <Muted>a great remote desktop.</Muted>
          </h2>
          <ul className="mt-8 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
            {PHONE_REASONS.map(([title, body]) => (
              <li key={title} className={`${CARD} p-6`}>
                <h3 className="text-[17px] font-medium tracking-tight">{title}</h3>
                <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{body}</p>
              </li>
            ))}
          </ul>
          <p className="mt-6 text-[14.5px] text-g-sub">
            See{" "}
            <a
              href="/remote-desktop/iphone-as-remote-desktop"
              className="text-g-text underline-offset-4 hover:underline"
            >
              using your iPhone as a remote desktop
            </a>{" "}
            and{" "}
            <a
              href="/remote-desktop/ipad-to-mac"
              className="text-g-text underline-offset-4 hover:underline"
            >
              remote desktop from iPad to Mac
            </a>
            .
          </p>
        </div>
      </section>

      <section className="mx-auto max-w-6xl px-5 py-16">
        <Eyebrow>Use cases</Eyebrow>
        <h2 className={`mt-4 max-w-3xl ${H2}`}>
          Every way to use <Muted>remote desktop on a Mac.</Muted>
        </h2>
        <ul className="mt-8 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {USE_CASES.map((u) => (
            <li key={u.slug}>
              <a
                href={`/remote-desktop/${u.slug}`}
                className={`${CARD} flex h-full flex-col p-6 transition hover:border-white/[0.16]`}
              >
                <span className="font-mono text-[12px] text-g-ter">{u.label}</span>
                <h3 className="mt-3 text-[18px] font-medium leading-snug tracking-tight text-g-text">
                  {u.h1}
                </h3>
                <p className="mt-2 text-[14px] leading-relaxed text-g-sub">{u.description}</p>
              </a>
            </li>
          ))}
        </ul>
      </section>

      <section className="mx-auto max-w-6xl px-5 pb-16">
        <Eyebrow>Remote desktop vs screen sharing</Eyebrow>
        <h2 className={`mt-4 max-w-3xl ${H2}`}>
          macOS Screen Sharing <Muted>or Desk?</Muted>
        </h2>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>
          macOS has Screen Sharing built in, and it&rsquo;s great between two Macs. From a phone you
          need more.
        </p>
        <div className={`${CARD} mt-8 overflow-x-auto`}>
          <table className="w-full min-w-[560px] text-left text-[14.5px]">
            <thead>
              <tr className="border-b border-white/[0.07] font-mono text-[12px] text-g-ter">
                <th scope="col" className="p-5 font-normal" />
                <th scope="col" className="p-5 font-normal">
                  macOS Screen Sharing
                </th>
                <th scope="col" className="p-5 font-normal text-g-text">
                  Desk
                </th>
              </tr>
            </thead>
            <tbody>
              {COMPARE.map((r) => (
                <tr key={r.what} className="border-b border-white/[0.05] last:border-0">
                  <th scope="row" className="p-5 font-normal text-g-sub">
                    {r.what}
                  </th>
                  <td className="p-5 text-g-sub">{r.screen}</td>
                  <td className="p-5 text-g-text">{r.desk}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className="mt-6 text-[14.5px] text-g-sub">
          Full comparison:{" "}
          <a
            href="/guides/remote-desktop-vs-screen-sharing-on-mac"
            className="text-g-text underline-offset-4 hover:underline"
          >
            remote desktop vs screen sharing on Mac
          </a>
          .
        </p>
      </section>

      <section className="mx-auto max-w-3xl px-5 pb-16">
        <Eyebrow>FAQ</Eyebrow>
        <h2 className={`mt-4 ${H2}`}>
          Remote desktop, <Muted>answered.</Muted>
        </h2>
        <div className="mt-8">
          <FaqList faqs={HUB_FAQS} />
        </div>
      </section>

      <CtaBand
        title={
          <>
            One app. <Muted>Every way you use your Mac.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
