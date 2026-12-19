import { createFileRoute } from "@tanstack/react-router";
import { Check, Minus } from "lucide-react";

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
import { breadcrumbSchema, faqSchema, pageHead, type Faq } from "@/lib/seo";

const PATH = "/why-desk";
const CRUMBS = [
  { name: "Home", path: "/" },
  { name: "Why Desk", path: PATH },
];

const PROMISES: { title: string; body: string; tone: Tone }[] = [
  {
    title: "Built for the phone in your hand",
    body: "The Mac's screen on top, a trackpad below, and a virtual display sized for your iPhone, so you aren't squinting at a shrunken 27-inch desktop.",
    tone: "blue",
  },
  {
    title: "Free to start, one plan for everything",
    body: "30 minutes of remote control and 10 Emma messages every day for free. Unlimited is one plan for every iPhone, iPad and Mac you own.",
    tone: "green",
  },
  {
    title: "Private by design",
    body: "Your screen goes straight from Mac to iPhone, end-to-end encrypted. Pairing needs the code shown on your Mac.",
    tone: "yellow",
  },
  {
    title: "Help built in",
    body: "Emma, an AI Mac tech, diagnoses problems and proposes fixes you approve. Autopilot does multi-step jobs while you watch.",
    tone: "purple",
  },
];

type Cell = true | false | string;
const ROWS: { label: string; desk: Cell; sharing: Cell; typical: Cell }[] = [
  {
    label: "Control a Mac from an iPhone or iPad",
    desk: true,
    sharing: "Mac to Mac only",
    typical: true,
  },
  {
    label: "Trackpad below the screen, made for one hand",
    desk: true,
    sharing: false,
    typical: "Usually tap-to-click on a scaled desktop",
  },
  { label: "Display sized for your phone", desk: true, sharing: false, typical: "Rarely" },
  {
    label: "Mac keyboard with ⌘, ⌥, esc and fn",
    desk: true,
    sharing: "Uses your Mac's keyboard",
    typical: "Varies",
  },
  { label: "Voice commands and dictation", desk: true, sharing: false, typical: "Rarely" },
  { label: "AI Mac tech that proposes fixes", desk: true, sharing: false, typical: false },
  {
    label: "Screen goes directly between your devices",
    desk: "Yes, end-to-end encrypted",
    sharing: "On your local network",
    typical: "Often relayed through the vendor's servers",
  },
  {
    label: "Price",
    desk: "Free plan; $4.99/mo for unlimited",
    sharing: "Included with macOS",
    typical: "Free tiers to per-seat business plans",
  },
  {
    label: "Devices per plan",
    desk: "Unlimited",
    sharing: "n/a",
    typical: "Often priced per device or seat",
  },
];

const FAQS: Faq[] = [
  {
    q: "What's the difference between Desk and the Mac's built-in Screen Sharing?",
    a: "Screen Sharing connects one Mac to another Mac. Desk connects an iPhone or iPad to your Mac, with a trackpad, a Mac keyboard, voice control and a display sized for your phone.",
  },
  {
    q: "Is Desk really free?",
    a: "Yes, the free plan gives you 30 minutes of remote control and 10 Emma messages a day with no card. Desk Unlimited is $4.99 a month or $29.99 a year after a 3-day trial.",
  },
  {
    q: "Does Desk send my screen through its servers?",
    a: "No. The picture and your input go directly between your iPhone and your Mac, encrypted end to end. Desk's server only helps look up a Mac by its Desk ID and runs Emma.",
  },
  {
    q: "Who is Desk for?",
    a: "Anyone who wants to use their own Mac from an iPhone or iPad: from the couch, from another room, from work or from abroad, or to run a Mac mini with no monitor.",
  },
];

function CellView({ v, strong = false }: { v: Cell; strong?: boolean }) {
  if (v === true)
    return (
      <span className="inline-flex items-center gap-1.5 text-g-green">
        <Check className="h-4 w-4" aria-hidden />
        <span className={strong ? "text-g-text" : "sr-only"}>Yes</span>
      </span>
    );
  if (v === false)
    return (
      <span className="inline-flex items-center text-g-ter">
        <Minus className="h-4 w-4" aria-hidden /> <span className="sr-only">No</span>
      </span>
    );
  return <span className={strong ? "text-g-text" : "text-g-sub"}>{v}</span>;
}

export const Route = createFileRoute("/why-desk")({
  head: () =>
    pageHead({
      title: "Why Desk: Remote Desktop Made for iPhone | Desk",
      description:
        "Why use Desk for remote desktop: built for the iPhone, free to start, end-to-end encrypted, with an AI Mac tech built in. See how it compares.",
      path: PATH,
      schema: [faqSchema(FAQS), breadcrumbSchema(CRUMBS)],
    }),
  component: WhyDesk,
});

function WhyDesk() {
  return (
    <PageShell>
      <section className="mx-auto max-w-6xl px-5 pb-14 pt-10 md:pt-16">
        <Crumbs items={CRUMBS} />
        <h1 className={`mt-6 max-w-3xl ${H1}`}>
          Why Desk? <Muted>Remote desktop that fits your iPhone.</Muted>
        </h1>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>
          Most remote desktop apps were designed for a computer at both ends, then squeezed onto a
          phone. Desk starts from the iPhone: it's free to start, your screen stays between your own
          devices, and when something on the Mac goes wrong, help is built in.
        </p>
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
      </section>

      <section className="mx-auto max-w-6xl px-5 pb-16">
        <div className="grid gap-3 sm:grid-cols-2">
          {PROMISES.map((p) => (
            <div key={p.title} className={`${CARD} p-6`}>
              <Dot tone={p.tone} />
              <h2 className="mt-4 text-[18px] font-medium tracking-tight">{p.title}</h2>
              <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{p.body}</p>
            </div>
          ))}
        </div>
      </section>

      <section className="border-y border-white/[0.05] bg-g-alt">
        <div className="mx-auto max-w-6xl px-5 py-16">
          <Eyebrow>Compare</Eyebrow>
          <h2 className={`mt-4 ${H2}`}>Desk vs. the usual options.</h2>
          <p className={`mt-4 max-w-2xl ${PROSE}`}>
            Compared in general terms with the Mac's built-in Screen Sharing and with typical
            general-purpose remote desktop apps. Other apps vary, so check the ones you're
            considering.
          </p>
          <div className={`${CARD} mt-8 overflow-x-auto`}>
            <table className="w-full min-w-[640px] text-left text-[14px]">
              <caption className="sr-only">
                Desk compared with Mac Screen Sharing and typical remote desktop apps
              </caption>
              <thead>
                <tr className="border-b border-white/[0.07] font-mono text-[12px] uppercase tracking-[0.08em] text-g-ter">
                  <th scope="col" className="p-4 font-normal">
                    Feature
                  </th>
                  <th scope="col" className="p-4 font-normal text-g-text">
                    Desk
                  </th>
                  <th scope="col" className="p-4 font-normal">
                    Mac Screen Sharing
                  </th>
                  <th scope="col" className="p-4 font-normal">
                    Typical remote desktop apps
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y divide-white/[0.05]">
                {ROWS.map((r) => (
                  <tr key={r.label}>
                    <th scope="row" className="p-4 font-normal text-g-text">
                      {r.label}
                    </th>
                    <td className="p-4">
                      <CellView v={r.desk} strong />
                    </td>
                    <td className="p-4">
                      <CellView v={r.sharing} />
                    </td>
                    <td className="p-4">
                      <CellView v={r.typical} />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </section>

      <section className="mx-auto max-w-3xl px-5 py-16">
        <Eyebrow>FAQ</Eyebrow>
        <h2 className={`mt-4 ${H2}`}>
          Still deciding? <Muted>Answers.</Muted>
        </h2>
        <div className="mt-8">
          <FaqList faqs={FAQS} />
        </div>
      </section>

      <CtaBand
        title={
          <>
            Try it free. <Muted>30 minutes, every day.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
