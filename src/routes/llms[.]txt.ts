import { createFileRoute } from "@tanstack/react-router";

import { ANSWERS } from "@/content/answers";
import { liveGuides } from "@/content/guides";
import { HOME_FAQS, STATIC_PAGES } from "@/content/site";
import { USE_CASES } from "@/content/useCases";
import { PRICES, SITE_URL } from "@/lib/seo";

/** Plain summary of Desk for AI assistants (https://llmstxt.org). */
function llms() {
  const link = (title: string, path: string, note: string) =>
    `- [${title}](${SITE_URL}${path}): ${note}`;
  return `# Desk

> Desk is a remote desktop app for the Mac. It turns an iPhone or iPad into a remote desktop for your Mac: the Mac's screen on top, a real trackpad and full Mac keyboard below. It includes Emma, an AI Mac tech, and Autopilot, which does multi-step jobs on the Mac while you watch.

Website: ${SITE_URL}

Desk works only between Apple devices: Desk for Mac needs macOS 14 Sonoma or later (Apple silicon and Intel); Desk for iPhone needs iOS or iPadOS 17 or later. Desk for iPhone is not on the App Store yet: Desk for Mac installs it on your iPhone, signed with your own Apple ID, and renews it automatically.

## Key features

- Remote control of a Mac from an iPhone or iPad: screen on top, trackpad below; rotate for full screen.
- Full Mac keyboard (esc, tab, control, option, command, arrows, fn) and hardware keyboard pass-through.
- Virtual display sized for the iPhone, so a Mac mini with no monitor still has a desktop.
- Works with a MacBook's lid closed while plugged into power.
- Voice: Smart voice ("Open Safari", "New tab") and Type only dictation ("new line", "scratch that").
- Autopilot: say a multi-step job; it clicks, types and scrolls while you watch. Asks before sending, posting, paying or deleting; never types passwords.
- Emma, AI Mac tech: diagnoses slow Macs, Wi-Fi, disk space, crashes and printers; asks before any change; dangerous commands are blocked.
- Quick actions: lock, display off, wake display, send/get clipboard, sleep Mac, picture quality.
- Private: screen and input go directly between devices, end-to-end encrypted. Pairing needs a 6-digit code shown on the Mac.
- Same Wi-Fi: finds the Mac automatically. Anywhere else: via Tailscale on both devices.

## Pricing

- Free plan: 30 minutes of remote control and 10 Emma messages per day. No card needed.
- Desk Unlimited: $${PRICES.monthly}/month or $${PRICES.yearly}/year, each with a 3-day free trial (card required; cancel before it ends to pay nothing).
- 24-hour pass: $${PRICES.pass}, one-off.
- Every plan covers unlimited iPhones, iPads and Macs.

## Key pages

${STATIC_PAGES.map((p) => link(p.title, p.path, p.summary)).join("\n")}

## Use cases

${USE_CASES.map((u) => link(u.h1, `/remote-desktop/${u.slug}`, u.description)).join("\n")}

## Answers

${ANSWERS.map((a) => link(a.question, `/answers/${a.slug}`, a.answer)).join("\n")}

## Guides

${liveGuides()
  .map((g) => link(g.h1, `/guides/${g.slug}`, g.summary))
  .join("\n")}

## FAQ

${HOME_FAQS.map((f) => `### ${f.q}\n${f.a}`).join("\n\n")}
`;
}

export const Route = createFileRoute("/llms.txt")({
  server: {
    handlers: {
      GET: () =>
        new Response(llms(), {
          headers: {
            "content-type": "text/plain; charset=utf-8",
            "cache-control": "public, max-age=3600",
          },
        }),
    },
  },
});
