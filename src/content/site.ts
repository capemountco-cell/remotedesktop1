import type { Faq } from "@/lib/seo";
import { ANSWERS } from "./answers";
import { liveGuides } from "./guides";
import { USE_CASES } from "./useCases";

/** The home page FAQ. Rendered collapsed on / and published as FAQPage JSON-LD. */
export const HOME_FAQS: Faq[] = [
  {
    q: "What is Desk?",
    a: "Desk is a remote desktop app for your Mac. It turns your iPhone or iPad into a remote desktop with the Mac's screen on top and a real trackpad and Mac keyboard below, plus Emma, an AI Mac tech, and Autopilot, which does jobs on your Mac while you watch.",
  },
  {
    q: "Is Desk free?",
    a: "Desk has a free plan with 30 minutes of remote control and 10 Emma messages a day. Desk Unlimited is $4.99 a month or $29.99 a year after a 3-day free trial, or $0.99 for a 24-hour pass.",
  },
  {
    q: "Do I need to be on the same Wi-Fi?",
    a: "No. On the same Wi-Fi, Desk finds your Mac automatically. Anywhere else, install Tailscale on both devices and sign in to the same account; Desk uses your Mac's Tailscale address.",
  },
  {
    q: "Is my screen sent through a server?",
    a: "No. The picture and your input go directly between your iPhone and your Mac, encrypted end to end with keys created when you pair. The Desk server only helps you look up a Mac by its Desk ID and runs Emma.",
  },
  {
    q: "What can Emma do on my Mac?",
    a: "It runs read-only diagnostics on its own and asks before anything that changes your Mac. Commands that could erase data, disable security or read passwords are blocked on the Mac itself. You can turn commands off in Desk for Mac at any time.",
  },
  {
    q: "What is Autopilot, and is it safe?",
    a: "Say a job with a few steps, like \u201cfind flights to Lisbon in March\u201d, and Autopilot does it on your Mac while you watch, one click at a time. It always asks before sending, posting, paying or deleting, and never types passwords. Say \u201cstop\u201d, touch the screen, or press Esc twice on the Mac to take over at once.",
  },
  {
    q: "Can I close my MacBook's lid?",
    a: "Yes, while it's plugged into power. Turn on the iPhone-sized display in Desk so macOS keeps a desktop to show.",
  },
  {
    q: "How many devices can I use?",
    a: "As many as you like. One plan covers all your iPhones, iPads and Macs. In the app, open Your plan, tap Add another device, and type the code on the other device.",
  },
  {
    q: "Do I need a card for the free trial?",
    a: "Yes. The 3-day trial starts with a card, and nothing is charged until it ends. Cancel any time before then and you won't pay.",
  },
  {
    q: "How does the iPhone app get installed?",
    a: "Desk for iPhone isn't on the App Store yet, so Desk for Mac installs it for you, signed with your own Apple ID. With a free Apple ID that signing lasts 7 days; Desk for Mac renews it and installs new versions on its own whenever your iPhone is plugged in or on the same Wi-Fi.",
  },
];

export type SitePage = {
  path: string;
  title: string;
  /** One line for llms.txt. */
  summary: string;
  lastmod: string;
  priority: number;
};

const SITE_UPDATED = "2026-12-26";

export const STATIC_PAGES: SitePage[] = [
  {
    path: "/",
    title: "Desk: remote desktop for your Mac from your iPhone",
    summary: "Home: features, real screenshots, pricing, downloads and FAQ.",
    lastmod: SITE_UPDATED,
    priority: 1,
  },
  {
    path: "/how-it-works",
    title: "How Desk works",
    summary: "Set up remote desktop from iPhone to Mac in three steps, with FAQ.",
    lastmod: SITE_UPDATED,
    priority: 0.9,
  },
  {
    path: "/why-desk",
    title: "Why Desk",
    summary: "What makes Desk different from typical remote desktop apps, with a comparison table.",
    lastmod: SITE_UPDATED,
    priority: 0.8,
  },
  {
    path: "/remote-desktop",
    title: "Remote desktop for Mac on your iPhone and iPad",
    summary:
      "What remote desktop is, how it works, why an iPhone makes a good remote desktop device, every use case, and a comparison with macOS Screen Sharing.",
    lastmod: SITE_UPDATED,
    priority: 0.9,
  },
  {
    path: "/answers",
    title: "Desk questions, answered",
    summary: "Direct answers to common questions about Desk.",
    lastmod: SITE_UPDATED,
    priority: 0.7,
  },
  {
    path: "/guides",
    title: "Remote desktop guides",
    summary: "How-to guides for controlling and fixing a Mac from an iPhone.",
    lastmod: SITE_UPDATED,
    priority: 0.7,
  },
];

/** Every public, indexable page. Feeds sitemap.xml, llms.txt and the footer. */
export function allPublicPages(): SitePage[] {
  return [
    ...STATIC_PAGES,
    ...USE_CASES.map((u) => ({
      path: `/remote-desktop/${u.slug}`,
      title: u.h1,
      summary: u.description,
      lastmod: u.updated,
      priority: 0.8,
    })),
    ...ANSWERS.map((a) => ({
      path: `/answers/${a.slug}`,
      title: a.question,
      summary: a.answer,
      lastmod: a.updated,
      priority: 0.6,
    })),
    ...liveGuides().map((g) => ({
      path: `/guides/${g.slug}`,
      title: g.h1,
      summary: g.summary,
      lastmod: g.updated ?? g.published,
      priority: 0.6,
    })),
  ];
}
