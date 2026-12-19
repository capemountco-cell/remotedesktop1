import { createFileRoute } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import {
  CARD,
  Crumbs,
  CtaBand,
  Dot,
  Eyebrow,
  FaqList,
  GetDeskCta,
  H1,
  H2,
  Muted,
  PROSE,
  TRUST_LINE,
  type Tone,
} from "@/components/site/ui";
import { breadcrumbSchema, faqSchema, howToSchema, pageHead, type Faq } from "@/lib/seo";

const PATH = "/how-it-works";
const CRUMBS = [
  { name: "Home", path: "/" },
  { name: "How it works", path: PATH },
];

const STEPS: { name: string; text: string; tone: Tone }[] = [
  {
    name: "Install Desk for Mac",
    text: "Download Desk.dmg, drag Desk to Applications and open it. The first time, right-click Desk › Open › Open, because it isn't from the App Store. Plug in your iPhone, sign in with your Apple ID, and Desk puts the iPhone app on your phone for you.",
    tone: "blue",
  },
  {
    name: "Allow two permissions and start sharing",
    text: "Give Desk Screen Recording and Accessibility permissions when it asks, so it can show your screen and move the pointer. Leave your Mac awake and signed in.",
    tone: "purple",
  },
  {
    name: "Pair your iPhone with one code",
    text: "Open Desk on your iPhone, tap Add a Mac and scan the QR code shown on your Mac, or type its 9-digit Desk ID and 6-digit pairing code. On the same Wi-Fi, Desk finds the Mac by itself.",
    tone: "yellow",
  },
  {
    name: "Control your Mac",
    text: "The Mac's screen appears on top and a trackpad fills the bottom of your iPhone. Tap to click, drag to move the pointer, use the shortcut row for ⌘C, ⌘V and ⌘Z, open the full Mac keyboard, or talk to it.",
    tone: "green",
  },
  {
    name: "Add Tailscale to use it anywhere",
    text: "Install Tailscale on your Mac and iPhone and sign in to the same account. Desk finds your Mac's Tailscale address by itself, so you can connect from anywhere without changing your router.",
    tone: "pink",
  },
];

const FAQS: Faq[] = [
  {
    q: "How long does setup take?",
    a: "About two minutes: install Desk for Mac, let it put Desk on your iPhone, allow two permissions and scan one QR code.",
  },
  {
    q: "What do I need to use Desk?",
    a: "A Mac with macOS 14 Sonoma or later (Apple silicon or Intel) and an iPhone or iPad with iOS 17 or later. An Apple ID, even a free one, is used to install the iPhone app.",
  },
  {
    q: "Why does Desk need Screen Recording and Accessibility?",
    a: "Screen Recording lets Desk send your Mac's screen to your iPhone. Accessibility lets it move the pointer and type for you. macOS asks you to allow both.",
  },
  {
    q: "Do I need to be on the same Wi-Fi?",
    a: "Only for Desk to find the Mac automatically. Anywhere else, use Tailscale on both devices.",
  },
  {
    q: "Is the connection encrypted?",
    a: "Yes. Your screen and input go directly between your devices, encrypted end to end with keys created when you pair.",
  },
];

export const Route = createFileRoute("/how-it-works")({
  head: () =>
    pageHead({
      title: "How Remote Desktop for Mac Works | Desk",
      description:
        "Set up remote desktop from iPhone to Mac in about two minutes: install Desk for Mac, allow two permissions, scan one code. Works anywhere with Tailscale.",
      path: PATH,
      schema: [
        howToSchema({
          name: "How to set up remote desktop from your iPhone to your Mac with Desk",
          description:
            "Install Desk for Mac, allow two permissions, pair your iPhone with one code, and control your Mac from anywhere.",
          totalTime: "PT2M",
          steps: STEPS,
        }),
        faqSchema(FAQS),
        breadcrumbSchema(CRUMBS),
      ],
    }),
  component: HowItWorks,
});

function HowItWorks() {
  return (
    <PageShell>
      <section className="mx-auto max-w-6xl px-5 pb-14 pt-10 md:pt-16">
        <Crumbs items={CRUMBS} />
        <h1 className={`mt-6 max-w-3xl ${H1}`}>
          How Desk works: <Muted>remote desktop for your Mac in two minutes.</Muted>
        </h1>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>
          Desk has two parts: Desk for Mac shares your Mac's screen, and Desk for iPhone shows it
          with a trackpad and a Mac keyboard below. They talk directly to each other, encrypted end
          to end. Here's the whole setup.
        </p>
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
      </section>

      <section className="border-y border-white/[0.05] bg-g-alt">
        <div className="mx-auto max-w-6xl px-5 py-16">
          <Eyebrow>Step by step</Eyebrow>
          <ol className="mt-8 grid gap-3 md:grid-cols-2 lg:grid-cols-3">
            {STEPS.map((s, i) => (
              <li key={s.name} className={`${CARD} p-7`}>
                <div className="flex items-center justify-between font-mono text-[12px] text-g-ter">
                  <span>
                    {String(i + 1).padStart(2, "0")} / {String(STEPS.length).padStart(2, "0")}
                  </span>
                  <Dot tone={s.tone} />
                </div>
                <h2 className="mt-6 text-[21px] font-light leading-snug tracking-[-0.02em] text-g-text">
                  {s.name}
                </h2>
                <p className="mt-3 text-[14.5px] leading-relaxed text-g-sub">{s.text}</p>
              </li>
            ))}
          </ol>
        </div>
      </section>

      <section className="mx-auto max-w-3xl px-5 py-16">
        <Eyebrow>FAQ</Eyebrow>
        <h2 className={`mt-4 ${H2}`}>
          Setup questions. <Muted>Answered.</Muted>
        </h2>
        <div className="mt-8">
          <FaqList faqs={FAQS} />
        </div>
      </section>

      <CtaBand
        title={
          <>
            Ready? <Muted>Start with Desk for Mac.</Muted>
          </>
        }
        body="One download. It puts Desk on your iPhone for you and keeps it up to date."
      />
    </PageShell>
  );
}
