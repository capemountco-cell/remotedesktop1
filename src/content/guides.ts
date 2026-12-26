/**
 * Guides: /guides/$slug, Article pages.
 *
 * Scheduled publishing: a guide whose `published` date is in the future is hidden (404, not in the
 * sitemap, hubs, footer or llms.txt) until that day (UTC). Add guides with upcoming dates to keep a
 * new page going live every day without a deploy.
 */
export type GuideSection = { h2: string; paras?: string[]; steps?: string[]; list?: string[] };

export type Guide = {
  slug: string;
  title: string;
  description: string;
  h1: string;
  /** Primary search this guide targets. */
  keyword: string;
  summary: string;
  sections: GuideSection[];
  published: string;
  updated?: string;
};

export const GUIDES: Guide[] = [
  {
    slug: "remote-desktop-into-a-mac-from-an-iphone",
    title: "How to Remote Desktop Into a Mac From iPhone | Desk",
    description:
      "Step-by-step: install Desk for Mac, pair your iPhone with one QR code, and control your Mac's screen, trackpad and keyboard from your phone.",
    h1: "How to remote desktop into a Mac from an iPhone",
    keyword: "remote desktop into mac from iphone",
    summary:
      "Install Desk for Mac, let it put Desk on your iPhone, allow two permissions on the Mac, and scan one QR code to pair. The whole setup takes about two minutes.",
    sections: [
      {
        h2: "What you need",
        list: [
          "A Mac with macOS 14 Sonoma or later (Apple silicon or Intel)",
          "An iPhone or iPad with iOS 17 or later",
          "An Apple ID (a free one works) and a USB cable for the first install",
        ],
      },
      {
        h2: "Set it up",
        steps: [
          "Download Desk for Mac, open Desk.dmg and drag Desk to Applications. The first time, right-click Desk › Open › Open.",
          "Plug in your iPhone, sign in with your Apple ID and click Put Desk on my iPhone.",
          "On the iPhone, go to Settings › General › VPN & Device Management and trust your Apple ID.",
          "On the Mac, allow Screen Recording and Accessibility when Desk asks, then start sharing.",
          "Open Desk on the iPhone, tap Add a Mac and scan the QR code on the Mac, or type its 9-digit Desk ID and 6-digit pairing code.",
        ],
      },
      {
        h2: "Using it",
        paras: [
          "The Mac's screen appears on top and a trackpad fills the bottom half. Tap the trackpad to click where the pointer is, or tap the Mac's screen to click exactly where you touched. The shortcut row has ⌘C, ⌘V and ⌘Z, and the keyboard button opens a full Mac keyboard.",
          "To reach the Mac away from home, add Tailscale to both devices; see the Tailscale guide.",
        ],
      },
    ],
    published: "2026-12-19",
  },
  {
    slug: "access-your-mac-remotely-with-tailscale",
    title: "Access Your Mac Remotely With Tailscale | Desk",
    description:
      "Reach your Mac from anywhere without port forwarding: install Tailscale on your Mac and iPhone, sign in to one account, and Desk does the rest.",
    h1: "How to access your Mac remotely with Tailscale",
    keyword: "access mac remotely",
    summary:
      "Tailscale builds a private network between your own devices. With it on your Mac and iPhone, Desk connects to your Mac from anywhere, with no router changes.",
    sections: [
      {
        h2: "Why Tailscale",
        paras: [
          "Your home router blocks incoming connections, which is good for security but means your phone can't reach your Mac from outside. Port forwarding opens a hole in that wall. Tailscale instead connects your devices to each other over an encrypted private network that only devices signed in to your account can join.",
        ],
      },
      {
        h2: "Set up Tailscale for Desk",
        steps: [
          "Install Tailscale on your Mac and sign in.",
          "Install Tailscale on your iPhone from the App Store and sign in with the same account.",
          "Check that both devices show as connected in the Tailscale app.",
          "Open Desk on your iPhone. Desk finds your Mac's Tailscale address by itself; tap Connect.",
        ],
      },
      {
        h2: "Tips for a good session away from home",
        list: [
          "Set Desk for Mac to keep the Mac awake, and keep it plugged in.",
          "Lower the picture quality in session settings on mobile data.",
          "Lock the Mac from session settings when you're done.",
        ],
      },
    ],
    published: "2026-12-19",
  },
  {
    slug: "use-a-mac-mini-without-a-monitor",
    title: "How to Use a Mac mini Without a Monitor | Desk",
    description:
      "Run a headless Mac mini and still get a full desktop: Desk's virtual display gives macOS a screen sized for your iPhone. No dummy plug needed.",
    h1: "How to use a Mac mini without a monitor",
    keyword: "mac mini without monitor",
    summary:
      "Set up Desk for Mac once with a screen attached, turn on Desk's virtual display and keep-awake, then unplug the monitor and control the Mac mini from your iPhone.",
    sections: [
      {
        h2: "The problem with headless Macs",
        paras: [
          "With no display connected, macOS may have no desktop to draw, so screen sharing shows nothing useful or a tiny default resolution. People often buy an HDMI dummy plug to trick the Mac into thinking a screen is attached.",
          "Desk for Mac adds a virtual display sized for your phone instead, so macOS always has a desktop to show and it fits your iPhone without shrinking.",
        ],
      },
      {
        h2: "Steps",
        steps: [
          "With a monitor attached (or over Screen Sharing from another Mac), install Desk for Mac and allow Screen Recording and Accessibility.",
          "Pair your iPhone by scanning the QR code.",
          "Turn on the virtual display and keep-awake in Desk for Mac.",
          "Make sure the Mac mini stays signed in, then unplug the monitor.",
          "Connect from Desk on your iPhone. Add Tailscale if you want to reach it from outside your home.",
        ],
      },
    ],
    published: "2026-12-19",
  },
  {
    slug: "use-a-macbook-remotely-with-the-lid-closed",
    title: "Use a MacBook Remotely With the Lid Closed | Desk",
    description:
      "Keep a closed MacBook awake and reachable from your iPhone: plug it in, turn on Desk's iPhone-sized display and choose lid-closed mode.",
    h1: "How to use a MacBook remotely with the lid closed",
    keyword: "macbook lid closed remote desktop",
    summary:
      "Plug the MacBook into power, turn on Desk's iPhone-sized display, and pick the lid-closed keep-awake mode in Desk for Mac. It asks for your password once.",
    sections: [
      {
        h2: "Why a closed MacBook normally disappears",
        paras: [
          "Closing the lid puts a MacBook to sleep unless an external display, keyboard and power are connected. Asleep, it can't answer a remote desktop connection, and with the built-in screen off there's no desktop to share.",
        ],
      },
      {
        h2: "Steps",
        steps: [
          "Plug the MacBook into power.",
          "In Desk for Mac, turn on the iPhone-sized display.",
          "Choose the lid-closed keep-awake mode and enter your Mac password when macOS asks.",
          "Close the lid and connect from Desk on your iPhone.",
        ],
      },
      {
        h2: "Good to know",
        list: [
          "The password prompt is macOS confirming a change to a system power setting. If you cancel, the previous mode stays.",
          "Put the MacBook on a hard surface so it can stay cool.",
          "Switch back to the normal mode when you want the lid to sleep the Mac again.",
        ],
      },
    ],
    published: "2026-12-19",
  },
  {
    slug: "mac-remote-desktop-security-checklist",
    title: "Mac Remote Desktop Security Checklist | Desk",
    description:
      "A practical checklist for using remote desktop on your Mac safely: encryption, pairing codes, macOS permissions, passwords and updates.",
    h1: "A security checklist for remote desktop on your Mac",
    keyword: "mac remote desktop security",
    summary:
      "Use an app that encrypts end to end and needs a code from the Mac to pair, give it only the permissions it needs, and keep your Mac's own defences on.",
    sections: [
      {
        h2: "Checklist",
        list: [
          "End-to-end encryption: the screen and your input should only be readable by your two devices. Desk encrypts with keys created when you pair.",
          "Pairing needs something only you can see: in Desk, the 6-digit code on your Mac's screen.",
          "Avoid opening router ports. Use a private network like Tailscale for access from outside.",
          "Grant only Screen Recording and Accessibility, and review them in System Settings › Privacy & Security.",
          "Use a strong Mac login password and turn on FileVault.",
          "Keep macOS and your remote desktop app up to date.",
          "Lock the Mac when you finish a remote session.",
          "For AI helpers, make sure changes need your approval. Desk's Emma asks before changing anything and blocks dangerous commands.",
        ],
      },
      {
        h2: "If you share your Mac",
        paras: [
          "When Autopilot is working, a purple edge and a status bar on the Mac show it, so anyone at the Mac can see. Still, tell people who share the Mac that you use remote access.",
        ],
      },
    ],
    published: "2026-12-19",
  },
  {
    slug: "fix-a-slow-mac-from-your-iphone",
    title: "How to Fix a Slow Mac From Your iPhone | Desk",
    description:
      "Find out why your Mac is slow without sitting at it: check memory, CPU and disk space remotely, and let Emma propose fixes you approve.",
    h1: "How to fix a slow Mac from your iPhone",
    keyword: "fix slow mac",
    summary:
      "Connect with Desk, ask Emma what's slowing the Mac down, and approve the fixes it proposes. The usual causes are an app using too much memory or CPU, or a nearly full disk.",
    sections: [
      {
        h2: "Common causes",
        list: [
          "An app or browser tab using a lot of memory or CPU",
          "A nearly full startup disk",
          "Too many apps opening at login",
          "A pending macOS update",
        ],
      },
      {
        h2: "Fix it with Emma",
        steps: [
          "Open Desk on your iPhone and tap Emma.",
          "Describe what you see, for example \u201cMy Mac is slow since this morning\u201d.",
          "Emma reads the Mac's memory and CPU and runs read-only checks, then explains what it found.",
          "Approve any fix by tapping Run. Admin steps ask for the Mac's password.",
        ],
      },
      {
        h2: "Fix it yourself",
        paras: [
          "Connect to your Mac with Desk, open Activity Monitor and sort by Memory or CPU to find the culprit. Check free space in System Settings › General › Storage.",
        ],
      },
    ],
    published: "2026-12-19",
  },
  {
    slug: "mac-keyboard-shortcuts-from-iphone",
    title: "Use Mac Keyboard Shortcuts From Your iPhone | Desk",
    description:
      "Press ⌘, ⌥, esc, fn and arrow keys on your Mac from your iPhone with Desk's full Mac keyboard, shortcut row and hardware keyboard pass-through.",
    h1: "How to use Mac keyboard shortcuts from your iPhone",
    keyword: "mac keyboard on iphone",
    summary:
      "Desk's on-screen Mac keyboard has the keys an iPhone keyboard lacks, the shortcut row puts copy, paste and undo one tap away, and a Bluetooth keyboard passes straight through.",
    sections: [
      {
        h2: "Three ways to type",
        list: [
          "Shortcut row: ⌘C, ⌘V and ⌘Z above the trackpad.",
          "Full Mac keyboard: esc, tab, control, option, command, arrow keys and fn.",
          "Hardware keyboard: pair a keyboard to your iPhone or iPad and Desk sends your layout, shortcuts and key repeat to the Mac.",
        ],
      },
      {
        h2: "Shortcuts worth knowing remotely",
        list: [
          "⌘-Space: Spotlight, the fastest way to open any app",
          "⌘-Tab: switch apps",
          "⌘-W / ⌘-Q: close a window / quit an app",
          "⌃-⌘-Q: lock the Mac",
        ],
      },
    ],
    published: "2026-12-20",
  },
  {
    slug: "remote-desktop-vs-screen-sharing-on-mac",
    title: "Remote Desktop vs Screen Sharing on Mac | Desk",
    description:
      "What's the difference between remote desktop and Mac screen sharing, and which should you use to control your Mac from an iPhone?",
    h1: "Remote desktop vs screen sharing on a Mac",
    keyword: "remote desktop vs screen sharing mac",
    summary:
      "Screen sharing mirrors a Mac's screen to another computer; a remote desktop app adds the controls you need to drive the Mac from a different kind of device, like an iPhone.",
    sections: [
      {
        h2: "Screen sharing",
        paras: [
          "macOS includes Screen Sharing for viewing and controlling one Mac from another Mac. It works well desk to desk, where you have a mouse, keyboard and a big screen on both ends.",
        ],
      },
      {
        h2: "Remote desktop on a phone",
        paras: [
          "On an iPhone you have a small touch screen and no mouse, so simply mirroring a big Mac display isn't enough. A phone remote desktop app needs a pointer you can drive with a thumb, Mac keys your phone doesn't have, and a screen layout that fits.",
          "That's what Desk adds: a trackpad below the Mac's screen, a full Mac keyboard, a virtual display sized for the iPhone, voice control, and sleep, wake and lock controls.",
        ],
      },
    ],
    published: "2026-12-21",
  },
  {
    slug: "dictate-text-on-your-mac-from-iphone",
    title: "How to Dictate Text on Your Mac From iPhone | Desk",
    description:
      "Talk into your iPhone and have the words typed on your Mac. Use Desk's Type only voice mode, with \u201cnew line\u201d and \u201cscratch that\u201d to edit.",
    h1: "How to dictate text on your Mac from your iPhone",
    keyword: "dictate on mac from iphone",
    summary:
      "Click into a text box on the Mac, switch Desk's voice panel to Type only, and talk. Pause, and Desk types it on the Mac.",
    sections: [
      {
        h2: "Steps",
        steps: [
          "Connect to your Mac with Desk and click into the text box you want to fill.",
          "Open the voice panel and choose Type only.",
          "Speak, then pause. Desk types what you said on the Mac.",
          "Say \u201cnew line\u201d to start a new line, or \u201cscratch that\u201d to remove the last thing you said.",
        ],
      },
      {
        h2: "When to use Smart voice instead",
        paras: [
          "Smart voice treats what you say as something to do, like \u201cOpen Safari\u201d or \u201cNew tab\u201d, using what's in front on your Mac. Use Type only when every word should end up as text.",
        ],
      },
    ],
    published: "2026-12-22",
  },
  {
    slug: "copy-and-paste-between-iphone-and-mac",
    title: "Copy and Paste Between iPhone and Mac Remotely | Desk",
    description:
      "Move text between your iPhone and a remote Mac with Desk's Send clipboard and Get clipboard, even when you're not on the same network.",
    h1: "How to copy and paste between your iPhone and a remote Mac",
    keyword: "copy paste iphone to mac remotely",
    summary:
      "In a Desk session, open session settings and tap Send clipboard to put your iPhone's clipboard on the Mac, or Get clipboard to bring the Mac's to your phone.",
    sections: [
      {
        h2: "iPhone to Mac",
        steps: [
          "Copy something on your iPhone.",
          "In Desk, open session settings and tap Send clipboard.",
          "Click where you want it on the Mac and tap ⌘V in the shortcut row.",
        ],
      },
      {
        h2: "Mac to iPhone",
        steps: [
          "Select text on the Mac and tap ⌘C in the shortcut row.",
          "Open session settings and tap Get clipboard.",
          "Paste it in any app on your iPhone.",
        ],
      },
    ],
    published: "2026-12-23",
  },
  {
    slug: "put-your-mac-to-sleep-and-wake-it-from-iphone",
    title: "Sleep and Wake Your Mac From Your iPhone | Desk",
    description:
      "Put your Mac to sleep from your iPhone when you're done, and wake it from Desk later, then sign in with the Desk keyboard.",
    h1: "How to put your Mac to sleep and wake it from your iPhone",
    keyword: "wake mac from iphone",
    summary:
      "Tap Sleep in Desk's session settings to put the Mac to sleep. Later, if Desk can't reach it, tap Wake Mac and connect, then type your password with the Desk keyboard.",
    sections: [
      {
        h2: "Sleep",
        paras: [
          "In a session, open session settings and tap Sleep Mac. You can also lock the Mac or turn its display off from the same menu.",
        ],
      },
      {
        h2: "Wake",
        steps: [
          "Open Desk on your iPhone and tap Connect on the Mac.",
          "If the Mac is asleep and can't be reached, Desk offers Wake Mac and connect.",
          "When the login screen appears, type your password with the Desk keyboard.",
        ],
      },
      {
        h2: "If it won't wake",
        list: [
          "Waking works best when your iPhone is on the same network as the Mac.",
          "To avoid the problem, set Desk for Mac to keep the Mac awake while you're away.",
        ],
      },
    ],
    published: "2026-12-24",
  },
  {
    slug: "fix-mac-wifi-that-keeps-dropping",
    title: "Fix Mac Wi-Fi That Keeps Dropping | Desk",
    description:
      "Why a Mac's Wi-Fi keeps disconnecting and what to check: signal, router, network settings. Let Emma run the checks and propose fixes.",
    h1: "How to fix Mac Wi-Fi that keeps dropping",
    keyword: "mac wifi keeps dropping",
    summary:
      "Check the signal and whether other devices drop too, forget and rejoin the network, and keep macOS up to date. Emma can run these checks for you and explain what it finds.",
    sections: [
      {
        h2: "Check these first",
        list: [
          "Do other devices drop at the same time? If yes, it's likely the router or internet connection.",
          "Is the Mac far from the router or behind thick walls?",
          "Is there a pending macOS update in System Settings › General › Software Update?",
          "Does forgetting the network and joining it again help?",
        ],
      },
      {
        h2: "Let Emma do it",
        steps: [
          "Open Emma in Desk and say \u201cMy Wi-Fi keeps dropping\u201d.",
          "Emma runs read-only network checks on the Mac and tells you what looks wrong.",
          "Approve any fix by tapping Run.",
        ],
      },
      {
        h2: "One caveat",
        paras: [
          "If the Mac's Wi-Fi drops while you're connected remotely, your session drops too. Do network fixes when you're on the same network or can reach the Mac another way.",
        ],
      },
    ],
    published: "2026-12-25",
  },
  {
    slug: "what-is-remote-desktop",
    title: "What Is Remote Desktop? How It Works, Simply | Desk",
    description:
      "Remote desktop lets you see and control a computer from another device. How it works, what you need, whether it's safe, and how to use it from an iPhone.",
    h1: "What is remote desktop?",
    keyword: "what is remote desktop",
    summary:
      "Remote desktop is software that shows a computer's screen on another device and sends your clicks and typing back, so you can use that computer as if you were sitting in front of it.",
    sections: [
      {
        h2: "Remote desktop in one sentence",
        paras: [
          "A remote desktop app streams the picture of a computer's screen to another device, like your phone, and sends your taps, clicks and keystrokes back to the computer. The computer does all the work; the device in your hand is a window and a set of controls.",
        ],
      },
      {
        h2: "How remote desktop works",
        steps: [
          "A small app on the computer (the host) captures its screen many times a second.",
          "The picture is compressed and sent over the network to your device (the client).",
          "Your touches, clicks and typing travel the other way and the host acts on them, as if a mouse and keyboard were plugged in.",
          "A secure pairing step makes sure only your devices can connect.",
        ],
      },
      {
        h2: "What people use remote desktop for",
        list: [
          "Getting a file or finishing a task on a home or office computer while away",
          "Running a computer without a monitor, like a Mac mini on a shelf",
          "Helping a family member fix a problem on their computer",
          "Controlling a computer connected to a TV from the couch",
          "Checking on long jobs: downloads, renders, backups",
        ],
      },
      {
        h2: "What you need",
        list: [
          "A remote desktop app on the computer you want to control, with permission to see the screen and control input",
          "The matching app on your phone, tablet or other computer",
          "A network path between them: the same Wi-Fi at home, or a private network like Tailscale when you're away",
        ],
      },
      {
        h2: "Is remote desktop safe?",
        paras: [
          "It is when the connection is encrypted and only devices you pair can connect. Avoid exposing a computer's remote access port directly to the internet, use a private network for access from outside, and remove devices you no longer use. Our Mac remote desktop security checklist covers each step.",
        ],
      },
      {
        h2: "Remote desktop from an iPhone",
        paras: [
          "Phones make great remote desktop devices because they're always with you, but they need different controls than a computer: there's no mouse, no \u2318 key and the screen is small. Desk is a remote desktop app built for exactly this case. It shows your Mac's screen on your iPhone with a trackpad and a full Mac keyboard below, adds an iPhone-sized display to the Mac, and lets you control it by voice.",
        ],
      },
    ],
    published: "2026-12-26",
  },
  {
    slug: "choose-a-remote-desktop-app-for-mac",
    title: "How to Choose a Remote Desktop App for Mac | Desk",
    description:
      "What to look for in a Mac remote desktop app for iPhone: phone-friendly controls, a fitting display, access from anywhere, security and price.",
    h1: "How to choose a remote desktop app for your Mac",
    keyword: "best remote desktop app for mac",
    summary:
      "If you'll control your Mac from a phone, choose an app built for a phone: a thumb-friendly pointer, real Mac keys, a display that fits the iPhone, simple access from anywhere, end-to-end encryption and a fair free plan.",
    sections: [
      {
        h2: "Start with the device in your hand",
        paras: [
          "Apps built for computer-to-computer control work well with a mouse and a big screen. On an iPhone you need a different set of controls, so decide first where you'll use it most. If the answer is your phone, judge every app by how it feels with one thumb.",
        ],
      },
      {
        h2: "Checklist",
        list: [
          "Pointer control: a trackpad you can use with a thumb, plus tapping the screen to click exactly where you touch",
          "Keyboard: \u2318, \u2325, \u2303, Esc, arrows and common shortcuts without hunting",
          "Display: a layout made for the phone, not a 27-inch desktop shrunk down",
          "Access from anywhere without port forwarding",
          "Security: end-to-end encryption and pairing that needs a code shown on the Mac",
          "Power control: keep the Mac awake, and sleep, lock and wake it remotely",
          "Price: a free plan good enough to try properly, and a clear paid plan",
        ],
      },
      {
        h2: "Built in: macOS Screen Sharing",
        paras: [
          "macOS includes Screen Sharing for controlling one Mac from another. It's a good choice between two Macs on the same network. From an iPhone it needs a separate VNC app and doesn't give you a phone-sized display or Mac-specific keys.",
        ],
      },
      {
        h2: "Where Desk fits",
        paras: [
          "Desk is made for controlling a Mac from an iPhone or iPad: a trackpad and Mac keyboard below the screen, an iPhone-sized virtual display, voice control, sleep, lock and wake, and Emma, an AI Mac tech. It's free for 30 minutes a day, and Desk Unlimited is $4.99 a month or $29.99 a year.",
        ],
      },
    ],
    published: "2026-12-27",
  },
  {
    slug: "remote-desktop-not-connecting-to-mac",
    title: "Remote Desktop Not Connecting to Your Mac? Fixes | Desk",
    description:
      "Can't connect to your Mac from your iPhone? Check these in order: the Mac is awake, Desk is open, the network, Tailscale and permissions.",
    h1: "Remote desktop not connecting to your Mac? Try these fixes",
    keyword: "remote desktop not connecting mac",
    summary:
      "Most failed connections come down to five things: the Mac is asleep, Desk for Mac isn't running, the devices aren't on the same network or Tailscale, a permission was turned off, or the iPhone app needs updating.",
    sections: [
      {
        h2: "Check these in order",
        steps: [
          "Is the Mac awake? Leave Keep awake on in Desk for Mac. If the Mac is asleep, tap Wake Mac in Desk; it works when the Mac allows wake for network access.",
          "Is Desk for Mac running? Look for its icon in the Mac's menu bar, and open Desk if it's missing.",
          "Are both devices on the same Wi-Fi? Away from home, are both signed in to the same Tailscale account with Tailscale turned on?",
          "Does Desk for Mac still have Screen Recording and Accessibility? Check System Settings \u203a Privacy & Security.",
          "Plug the iPhone into the Mac once so Desk for Mac can renew and update the iPhone app.",
        ],
      },
      {
        h2: "Connected but the picture is slow",
        list: [
          "Lower the picture quality in session settings, especially on mobile data",
          "Move closer to the router, or use the 5 GHz Wi-Fi band",
          "Turn on the iPhone-sized display so the Mac sends a smaller picture",
        ],
      },
      {
        h2: "Still stuck?",
        paras: [
          "Quit Desk for Mac and open it again, then try again. If the Mac's network itself is the problem, fix that first: a Mac that keeps dropping Wi-Fi will drop your remote session too.",
        ],
      },
    ],
    published: "2026-12-28",
  },
];

const todayUtc = () => new Date().toISOString().slice(0, 10);

/** Guides whose publish date has arrived, newest first. */
export function liveGuides(today = todayUtc()) {
  return GUIDES.filter((g) => g.published <= today).sort((a, b) =>
    b.published.localeCompare(a.published),
  );
}

export function findLiveGuide(slug: string, today = todayUtc()) {
  const g = GUIDES.find((x) => x.slug === slug);
  return g && g.published <= today ? g : undefined;
}
