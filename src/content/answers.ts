import type { Faq } from "@/lib/seo";

/**
 * Answer pages: /answers/$slug. One per question people type into Google or ask an AI assistant.
 * `answer` is the first sentence on the page and must answer the question directly.
 */
export type Answer = {
  slug: string;
  question: string;
  title: string;
  description: string;
  answer: string;
  body: string[];
  faqs: Faq[];
  /** Related internal links: [label, path]. */
  related: [string, string][];
  updated: string;
};

export const ANSWERS: Answer[] = [
  {
    slug: "is-desk-free",
    question: "Is Desk free?",
    title: "Is Desk Remote Desktop Free? | Desk",
    description:
      "Yes: Desk has a free plan with 30 minutes of remote control and 10 Emma messages a day. Unlimited starts at $4.99 a month after a 3-day trial.",
    answer:
      "Yes. Desk has a free plan that gives you 30 minutes of remote control and 10 messages with Emma, the AI Mac tech, every day.",
    body: [
      "The free allowance resets every day. When you need more, Desk Unlimited removes the limits for $4.99 a month or $29.99 a year, and both start with a 3-day free trial. You add a card to start the trial, nothing is charged until it ends, and you can cancel before then.",
      "If you only need Desk for a day, a 24-hour pass costs $0.99 and is not a subscription. Every plan covers unlimited devices: all your iPhones, iPads and Macs.",
    ],
    faqs: [
      {
        q: "Do I need a card for the free trial?",
        a: "Yes. The 3-day trial starts with a card, and nothing is charged until it ends. Cancel any time before then and you won't pay.",
      },
      {
        q: "Does the free plan need a card?",
        a: "No. The daily free allowance of 30 minutes and 10 Emma messages doesn't need a card.",
      },
      {
        q: "How much is Desk Unlimited?",
        a: "$4.99 a month or $29.99 a year, each with a 3-day free trial, or $0.99 for a one-off 24-hour pass.",
      },
    ],
    related: [
      ["Pricing", "/#pricing"],
      ["How to cancel", "/answers/how-to-cancel-desk"],
      ["Why Desk", "/why-desk"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "is-desk-on-the-app-store",
    question: "Is Desk on the App Store?",
    title: "Is Desk on the App Store? How to Install It | Desk",
    description:
      "Not yet. Desk for Mac installs Desk on your iPhone for you, signed with your own Apple ID, and keeps it renewed and up to date.",
    answer:
      "Not yet. You download Desk for Mac from this site, and it installs Desk on your iPhone for you, signed with your own Apple ID.",
    body: [
      "Open Desk.dmg, drag Desk to Applications, and open it (the first time, right-click Desk › Open › Open, because it isn't from the App Store). Plug in your iPhone, sign in with your Apple ID, and click Put Desk on my iPhone.",
      "On the iPhone, go to Settings › General › VPN & Device Management and trust your Apple ID. With a free Apple ID that signing lasts 7 days; Desk for Mac renews it and installs new versions on its own whenever your iPhone is plugged in or on the same Wi-Fi.",
    ],
    faqs: [
      {
        q: "Why isn't Desk on the App Store?",
        a: "Desk for iPhone isn't on the App Store yet. Until it is, Desk for Mac installs and renews it for you.",
      },
      {
        q: "Can I install the iPhone app myself?",
        a: "Yes. You can download the .ipa from the Download section and install it with your own tools, but Desk for Mac does it for you and keeps it renewed.",
      },
    ],
    related: [
      ["Download Desk", "/#download"],
      ["How it works", "/how-it-works"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "is-desk-safe",
    question: "Is Desk safe and private?",
    title: "Is Desk Remote Desktop Safe and Private? | Desk",
    description:
      "Yes. Desk sends your screen straight from Mac to iPhone, end-to-end encrypted, and pairing needs the code shown on your Mac.",
    answer:
      "Yes. Your Mac's screen and your input go directly between your iPhone and your Mac, encrypted end to end with keys created when you pair.",
    body: [
      "Pairing a new iPhone needs the code shown on your Mac, so knowing a Desk ID alone doesn't let anyone in. Desk's server only helps your iPhone look up a Mac by its Desk ID and runs Emma; it doesn't carry your screen.",
      "Emma, the AI Mac tech, runs read-only checks on its own and asks before anything that changes your Mac. Commands that could erase data, disable security or read passwords are blocked on the Mac itself, and you can turn Emma's commands off in Desk for Mac. Autopilot asks before sending, posting, paying or deleting, and never types passwords.",
    ],
    faqs: [
      {
        q: "Is my screen sent through a server?",
        a: "No. The picture and your input go directly between your iPhone and your Mac. The Desk server only looks up Macs by Desk ID and runs Emma.",
      },
      {
        q: "Can someone connect to my Mac with just my Desk ID?",
        a: "No. Pairing also needs the 6-digit code shown on your Mac.",
      },
    ],
    related: [
      ["Security checklist", "/guides/mac-remote-desktop-security-checklist"],
      ["What is Emma?", "/answers/what-is-emma"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "does-desk-need-the-same-wifi",
    question: "Does Desk need the same Wi-Fi?",
    title: "Does Desk Need the Same Wi-Fi? | Desk",
    description:
      "No. On the same Wi-Fi Desk finds your Mac by itself; anywhere else, install Tailscale on both devices and Desk uses your Mac's Tailscale address.",
    answer:
      "No. On the same Wi-Fi Desk finds your Mac automatically, and anywhere else it connects through Tailscale on both devices.",
    body: [
      "Tailscale creates a private network between your own devices. Install it on your Mac and your iPhone, sign in to the same account, and Desk finds the Mac's Tailscale address by itself. You don't need to open ports on your router.",
      "Your screen still goes straight between your devices, encrypted end to end.",
    ],
    faqs: [
      {
        q: "Does Desk work on mobile data?",
        a: "Yes, with Tailscale on both devices. Lower the picture quality in session settings for a smoother session on a slow connection.",
      },
      {
        q: "Do I need to set up port forwarding?",
        a: "No. Tailscale handles the connection between your devices.",
      },
    ],
    related: [
      ["Remote desktop from anywhere", "/remote-desktop/from-anywhere"],
      ["Tailscale guide", "/guides/access-your-mac-remotely-with-tailscale"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "does-desk-work-on-windows-or-android",
    question: "Does Desk work on Windows or Android?",
    title: "Does Desk Work on Windows or Android? | Desk",
    description:
      "No. Desk is made for Apple devices: control a Mac (macOS 14+) from an iPhone or iPad (iOS 17+). Windows PCs and Android phones aren't supported.",
    answer:
      "No. Desk controls a Mac running macOS 14 Sonoma or later from an iPhone or iPad running iOS 17 or later.",
    body: [
      "Focusing on Apple devices is what lets Desk feel native: a real Mac keyboard with ⌘ and ⌥, hardware keyboard pass-through, a virtual display sized for your iPhone, and sleep, wake and lock controls built for macOS.",
      "Desk for Mac runs on Apple silicon and Intel Macs.",
    ],
    faqs: [
      {
        q: "Can I control a Windows PC with Desk?",
        a: "No. Desk only connects to Macs.",
      },
      {
        q: "Does Desk work on older Macs?",
        a: "Desk for Mac needs macOS 14 Sonoma or later, on Apple silicon or Intel.",
      },
    ],
    related: [
      ["iPhone to Mac", "/remote-desktop/iphone-to-mac"],
      ["iPad to Mac", "/remote-desktop/ipad-to-mac"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "can-desk-work-with-the-lid-closed",
    question: "Can Desk work with my MacBook's lid closed?",
    title: "Can Desk Work With the MacBook Lid Closed? | Desk",
    description:
      "Yes, while the MacBook is plugged into power. Turn on Desk's iPhone-sized display so macOS keeps a desktop to show.",
    answer:
      "Yes, while your MacBook is plugged into power. Turn on the iPhone-sized display in Desk so macOS keeps a desktop to show.",
    body: [
      "Choose the lid-closed keep-awake mode in Desk for Mac. It changes a macOS power setting, so the Mac asks for your administrator password once; if you cancel, the previous mode stays.",
    ],
    faqs: [
      {
        q: "Will my MacBook overheat with the lid closed?",
        a: "Give it airflow: a closed MacBook on a hard surface stays cooler than one on a bed or sofa.",
      },
    ],
    related: [
      ["MacBook lid closed", "/remote-desktop/macbook-lid-closed"],
      ["Lid closed guide", "/guides/use-a-macbook-remotely-with-the-lid-closed"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "what-is-emma",
    question: "What is Emma in Desk?",
    title: "What Is Emma, Desk's AI Mac Tech? | Desk",
    description:
      "Emma is the AI Mac tech built into Desk. It looks at your Mac, runs safe diagnostics, explains the problem and proposes fixes you approve.",
    answer:
      "Emma is the AI Mac tech built into Desk: describe a problem and Emma looks at your Mac's screen and system, runs safe diagnostics and proposes fixes.",
    body: [
      "Emma helps with slow Macs, Wi-Fi, disk space, crashes and printers. You can chat or start a voice call and be talked through it hands-free. Nothing that changes your Mac runs until you tap Run, and admin steps ask for the Mac's password.",
      "For jobs that need clicking, like System Settings, Software Update or an app's menus, Emma hands the work to Autopilot. The free plan includes 10 Emma messages a day.",
    ],
    faqs: [
      {
        q: "Can Emma break my Mac?",
        a: "Emma asks before anything that changes your Mac, and commands that could erase data, disable security or read passwords are blocked on the Mac itself.",
      },
      {
        q: "Can I turn Emma's commands off?",
        a: "Yes, in Desk for Mac at any time.",
      },
    ],
    related: [
      ["AI Mac tech support", "/remote-desktop/mac-tech-support"],
      ["Fix a slow Mac from your phone", "/guides/fix-a-slow-mac-from-your-iphone"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "what-is-autopilot",
    question: "What is Desk Autopilot?",
    title: "What Is Desk Autopilot? | Desk",
    description:
      "Autopilot does multi-step jobs on your Mac while you watch: say the job and it clicks, types and scrolls, asking before anything important.",
    answer:
      "Autopilot is Desk's hands-free mode: say a job with a few steps and it does it on your Mac one click at a time while you watch.",
    body: [
      "Start it from the voice panel, or begin with \u201cAutopilot, \u2026\u201d. It looks at your Mac's screen and clicks, types and scrolls in your apps. A purple edge and a status bar on the Mac show it's working, and the step list on your iPhone shows exactly what it's doing.",
      "Autopilot always asks before sending, posting, paying or deleting, and never types passwords. Say \u201cstop\u201d, touch the screen, or press Esc twice on the Mac to take over at once.",
    ],
    faqs: [
      {
        q: "What kind of jobs can Autopilot do?",
        a: "Jobs with a few steps in your Mac's apps, like \u201cfind flights to Lisbon in March\u201d or changing a setting in System Settings.",
      },
      {
        q: "How do I stop Autopilot?",
        a: "Say \u201cstop\u201d, touch the screen, or press Esc twice on the Mac.",
      },
    ],
    related: [
      ["Voice control for Mac", "/remote-desktop/voice-control-mac"],
      ["Is Desk safe?", "/answers/is-desk-safe"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "how-many-devices-can-i-use",
    question: "How many devices can I use with Desk?",
    title: "How Many Devices Can I Use With Desk? | Desk",
    description:
      "As many as you like. One Desk plan covers every iPhone, iPad and Mac you own, and one app holds all your Macs.",
    answer: "As many as you like: one Desk plan covers every iPhone, iPad and Mac you own.",
    body: [
      "To add another iPhone or iPad to your plan, open Your plan in the app, tap Add another device, and type the code on the other device. To add another Mac, install Desk for Mac on it and pair it from the Add a Mac screen.",
    ],
    faqs: [
      {
        q: "Can I control several Macs from one iPhone?",
        a: "Yes. All your Macs appear on Desk's home screen; tap Connect on the one you want.",
      },
    ],
    related: [["Pricing", "/#pricing"]],
    updated: "2026-12-19",
  },
  {
    slug: "how-to-cancel-desk",
    question: "How do I cancel Desk?",
    title: "How to Cancel a Desk Subscription | Desk",
    description:
      "Cancel any time in the Desk app on your iPhone under Your plan. Cancel during the 3-day trial and you won't be charged.",
    answer: "Open the Desk app on your iPhone, go to Your plan, and cancel there at any time.",
    body: [
      "If you cancel during the 3-day free trial, you won't be charged. After cancelling a subscription, you can still use Desk's free daily allowance of 30 minutes of remote control and 10 Emma messages.",
      "Payments are handled by Stripe, and the 24-hour pass is a one-off payment with nothing to cancel.",
    ],
    faqs: [
      {
        q: "Do I keep the free plan after cancelling?",
        a: "Yes. The free daily allowance of 30 minutes and 10 Emma messages stays available.",
      },
    ],
    related: [
      ["Is Desk free?", "/answers/is-desk-free"],
      ["Pricing", "/#pricing"],
    ],
    updated: "2026-12-19",
  },
  {
    slug: "what-is-a-desk-id",
    question: "What is a Desk ID?",
    title: "What Is a Desk ID? | Desk",
    description:
      "A Desk ID is the 9-digit number that identifies your Mac in Desk. Type it with the 6-digit pairing code to add a Mac on your iPhone.",
    answer: "A Desk ID is the 9-digit number that identifies your Mac in Desk.",
    body: [
      "Desk for Mac shows its Desk ID and a QR code. On your iPhone, scan the QR code, or type the Desk ID and the 6-digit pairing code shown on the Mac. The pairing code is what proves you're in front of that Mac, so sharing a Desk ID alone doesn't give anyone access.",
    ],
    faqs: [
      {
        q: "Where do I find my Desk ID?",
        a: "In Desk for Mac, next to the QR code you scan to pair.",
      },
    ],
    related: [
      ["How it works", "/how-it-works"],
      ["Is Desk safe?", "/answers/is-desk-safe"],
    ],
    updated: "2026-12-19",
  },
];

export function findAnswer(slug: string) {
  return ANSWERS.find((a) => a.slug === slug);
}
