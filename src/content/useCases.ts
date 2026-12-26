import type { Faq } from "@/lib/seo";

/**
 * Programmatic landing pages: /remote-desktop/$use. One entry = one page.
 * Keep titles under 60 characters and descriptions under 155. Every claim must match what Desk does.
 */
export type UseCase = {
  slug: string;
  /** Short label for links and the footer. */
  label: string;
  title: string;
  description: string;
  h1: string;
  intro: string;
  tips: [string, string, string];
  settings: { label: string; value: string }[];
  faqs: Faq[];
  updated: string;
};

export const USE_CASES: UseCase[] = [
  {
    slug: "iphone-to-mac",
    label: "iPhone to Mac",
    title: "Remote Desktop from iPhone to Mac | Desk",
    description:
      "Control your Mac from your iPhone: the Mac's screen on top, a real trackpad and Mac keyboard below. Free to start, set up in two minutes.",
    h1: "Remote desktop from your iPhone to your Mac",
    intro:
      "Most remote desktop apps squeeze a whole Mac onto a phone and make you poke at it. Desk was built the other way round: the Mac's screen sits on top, and the lower half of your iPhone becomes a trackpad with a row of shortcut keys, so you can click, scroll and type with one thumb. Rotate the phone and the Mac fills the screen.",
    tips: [
      "Tap the trackpad to click where the pointer is. Tap the Mac's screen itself to click exactly where you touched.",
      "Use the shortcut row for ⌘C, ⌘V and ⌘Z instead of opening the full keyboard every time.",
      "Turn on the iPhone-sized display in Desk for Mac so windows are laid out for your phone, not shrunk from a big monitor.",
    ],
    settings: [
      { label: "Display", value: "iPhone-sized virtual display" },
      { label: "Picture quality", value: "Auto on Wi-Fi, lower it on mobile data" },
      { label: "Input", value: "Trackpad + shortcut row" },
    ],
    faqs: [
      {
        q: "Can I control my Mac from my iPhone for free?",
        a: "Yes. Desk's free plan gives you 30 minutes of remote control and 10 Emma messages every day. Desk Unlimited removes the limits.",
      },
      {
        q: "Which iPhones and Macs does Desk support?",
        a: "Desk for iPhone needs iOS 17 or later. Desk for Mac needs macOS 14 Sonoma or later and runs on Apple silicon and Intel Macs.",
      },
      {
        q: "Does the iPhone need to be on the same Wi-Fi as the Mac?",
        a: "Only to find it automatically. Away from home, install Tailscale on both devices and Desk connects through your own Tailscale network.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "iphone-as-remote-desktop",
    label: "iPhone as a remote desktop",
    title: "Use Your iPhone as a Remote Desktop for Mac | Desk",
    description:
      "Turn the iPhone in your pocket into a remote desktop: see your Mac's screen, click with a trackpad and type on a real Mac keyboard. Free plan.",
    h1: "Use your iPhone as a remote desktop for your Mac",
    intro:
      "Your iPhone is already the computer you always have with you. Desk makes it a remote desktop device for your Mac: the Mac's screen on top, a thumb-sized trackpad and a row of Mac keys below, and a full Mac keyboard one tap away. Check on a download, answer a message in a Mac app, or grab a file from the Mac at home, all from your phone, with no laptop to carry.",
    tips: [
      "Hold the phone upright for one-thumb control with the trackpad, or rotate it to fill the screen with your Mac.",
      "Pinch the Mac's screen to zoom in on small text, and tap the screen itself to click exactly where you touched.",
      "Use Smart voice mode to say things like \u201copen Safari\u201d or \u201cnew tab\u201d instead of reaching for menus.",
    ],
    settings: [
      { label: "Display", value: "iPhone-sized virtual display" },
      { label: "Input", value: "Trackpad + shortcut row, keyboard on demand" },
      { label: "Away from home", value: "Tailscale on both devices" },
    ],
    faqs: [
      {
        q: "Can I use my iPhone as a remote desktop?",
        a: "Yes. Install Desk for Mac, let it put Desk on your iPhone, and pair them with one QR code. Your iPhone then shows the Mac's screen and controls it with a trackpad, a Mac keyboard and your voice.",
      },
      {
        q: "Is the iPhone screen big enough for a remote desktop?",
        a: "Desk can add an iPhone-sized virtual display to your Mac, so windows are laid out for your phone instead of shrunk from a big monitor. You can also pinch to zoom and rotate to landscape.",
      },
      {
        q: "Does it work with an iPad too?",
        a: "Yes. The same Desk app runs on iPhone and iPad, and one plan covers all your devices.",
      },
      {
        q: "Can I use my iPhone as a remote desktop for a Windows PC?",
        a: "Not with Desk. Desk connects iPhones and iPads to Macs running macOS 14 Sonoma or later.",
      },
    ],
    updated: "2026-12-26",
  },
  {
    slug: "remote-desktop-app-for-mac",
    label: "Remote desktop app for Mac",
    title: "Remote Desktop App for Mac, Made for iPhone | Desk",
    description:
      "Desk is a remote desktop app for Mac built for your phone: a trackpad, a full Mac keyboard, voice control, sleep and wake, and an AI Mac tech.",
    h1: "A remote desktop app for your Mac, made for your phone",
    intro:
      "Most remote desktop apps were designed for one computer controlling another, then squeezed onto a phone. Desk starts from the iPhone: it gives you the controls a Mac needs and a phone lacks, including a pointer you drive with your thumb, keys like \u2318, \u2325 and Esc, and a display sized for the phone. Desk for Mac runs in the menu bar, keeps the Mac awake for you, and sends the picture straight to your iPhone, encrypted end to end.",
    tips: [
      "Leave Desk for Mac running in the menu bar so your iPhone can connect any time.",
      "Leave Keep awake on in Desk for Mac so the Mac is ready when you are, even with a MacBook lid closed on power.",
      "Sleep, lock and wake the Mac from your iPhone, without touching it.",
    ],
    settings: [
      { label: "Mac", value: "macOS 14 Sonoma or later, Apple silicon or Intel" },
      { label: "iPhone or iPad", value: "iOS or iPadOS 17 or later" },
      { label: "Permissions", value: "Screen Recording and Accessibility" },
    ],
    faqs: [
      {
        q: "What is the best remote desktop app for Mac on iPhone?",
        a: "Pick one built for a phone: a thumb-friendly pointer, a real Mac keyboard, a display that fits the iPhone and easy access from anywhere. Desk was built around exactly that, and it adds voice control and an AI Mac tech.",
      },
      {
        q: "Is Desk a VNC app?",
        a: "No. Desk uses its own encrypted connection between your iPhone and your Mac, with its own Mac app, so you don't need to turn on Screen Sharing or set up a VNC password.",
      },
      {
        q: "Does Desk work on Apple silicon and Intel Macs?",
        a: "Yes. Desk for Mac runs on both, on macOS 14 Sonoma or later.",
      },
    ],
    updated: "2026-12-26",
  },
  {
    slug: "free-remote-desktop-for-mac",
    label: "Free remote desktop",
    title: "Free Remote Desktop for Mac From iPhone | Desk",
    description:
      "Use Desk free: 30 minutes of remote control and 10 Emma messages every day, on as many iPhones, iPads and Macs as you like. No card needed.",
    h1: "Free remote desktop for your Mac, from your iPhone",
    intro:
      "Desk's free plan is a real remote desktop, not a demo: every day you get 30 minutes of remote control and 10 messages with Emma, Desk's AI Mac tech, with the same trackpad, keyboard, voice control and picture quality as the paid plan. Most quick jobs, like finding a file, checking on a render or restarting an app, take a couple of minutes. If you need more, Desk Unlimited removes the limits, or a $0.99 pass unlocks a single day.",
    tips: [
      "End the session when you're done; free minutes only count while you're connected.",
      "Use voice commands and the shortcut row to get quick jobs done in fewer minutes.",
      "Need a long session one day? A 24-hour pass is $0.99, with no subscription.",
    ],
    settings: [
      { label: "Free every day", value: "30 minutes of remote control + 10 Emma messages" },
      { label: "Resets", value: "Every day at midnight UTC" },
      { label: "Devices", value: "Unlimited iPhones, iPads and Macs" },
    ],
    faqs: [
      {
        q: "Is there a free remote desktop app for Mac?",
        a: "Yes. Desk is free to use for 30 minutes of remote control and 10 Emma messages a day, with no card needed. Desk Unlimited is $4.99 a month or $29.99 a year after a 3-day free trial.",
      },
      {
        q: "What happens when my free minutes run out?",
        a: "The session ends and your minutes reset the next day. You can buy a $0.99 24-hour pass or start Desk Unlimited to keep going.",
      },
      {
        q: "Does the free plan have ads or lower quality?",
        a: "No. The free plan has no ads and uses the same picture quality and controls as Desk Unlimited.",
      },
    ],
    updated: "2026-12-26",
  },
  {
    slug: "ipad-to-mac",
    label: "iPad to Mac",
    title: "Remote Desktop from iPad to Mac | Desk",
    description:
      "Use your iPad as a remote desktop for your Mac, with a trackpad, a full Mac keyboard and hardware keyboard support. Free to start.",
    h1: "Remote desktop from your iPad to your Mac",
    intro:
      "An iPad has room for a proper view of your Mac. Desk shows the Mac's screen with a trackpad and shortcut keys, and if your iPad has a keyboard attached, Desk sends your keys straight to the Mac with your layout, shortcuts and key repeat working as if the keyboard were plugged into the Mac.",
    tips: [
      "Attach a hardware keyboard: ⌘-Tab, ⌘-Space and the rest go to the Mac, not the iPad.",
      "Hold the iPad in landscape for the widest view of the Mac's desktop.",
      "One Desk plan covers your iPad, your iPhone and all your Macs, so you can switch devices mid-task.",
    ],
    settings: [
      { label: "Orientation", value: "Landscape" },
      { label: "Keyboard", value: "Hardware keyboard, or Desk's on-screen Mac keyboard" },
      { label: "Picture quality", value: "High on Wi-Fi" },
    ],
    faqs: [
      {
        q: "Does Desk work on iPad?",
        a: "Yes. Desk for iPhone also runs on iPad with iPadOS 17 or later, and one plan covers every iPhone, iPad and Mac you own.",
      },
      {
        q: "Can I use my iPad's keyboard to type on my Mac?",
        a: "Yes. Desk passes a paired or attached hardware keyboard through to the Mac, including shortcuts and key repeat.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "mac-mini-without-monitor",
    label: "Mac mini without a monitor",
    title: "Use a Mac mini Without a Monitor | Desk",
    description:
      "Run a Mac mini with no screen attached. Desk adds a virtual display sized for your iPhone, so you still get a full desktop to control remotely.",
    h1: "Remote desktop for a Mac mini with no monitor",
    intro:
      "A Mac mini in a cupboard, under the TV or on a shelf as a home server rarely has a screen. Without one, macOS can have no desktop to share. Desk for Mac adds a virtual display sized for your phone, so even a headless Mac mini gives you a full desktop you can control from your iPhone.",
    tips: [
      "Set up Desk for Mac once with a screen or another Mac's screen sharing, allow Screen Recording and Accessibility, then unplug the monitor.",
      "Leave the Mac mini signed in and set to stay awake in Desk for Mac.",
      "Add Tailscale to reach your Mac mini from outside your home network.",
    ],
    settings: [
      { label: "Display", value: "Virtual display on" },
      { label: "Keep awake", value: "On" },
      { label: "Remote access", value: "Tailscale on both devices" },
    ],
    faqs: [
      {
        q: "Can I use a Mac mini without a monitor?",
        a: "Yes. Desk for Mac adds a virtual display sized for your iPhone, so macOS keeps a desktop to show when no monitor is connected.",
      },
      {
        q: "Do I need an HDMI dummy plug?",
        a: "Not with Desk. Its virtual display gives macOS a screen to draw, which is what a dummy plug is usually used for.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "from-anywhere",
    label: "From anywhere",
    title: "Remote Desktop to Your Mac From Anywhere | Desk",
    description:
      "Reach your Mac from work, a café or abroad. Desk connects through your own Tailscale network, and your screen stays end-to-end encrypted.",
    h1: "Remote desktop to your Mac from anywhere",
    intro:
      "At home, Desk finds your Mac on Wi-Fi by itself. Away from home, it uses Tailscale, a private network you set up between your own devices. Install Tailscale on your Mac and iPhone, sign in to the same account, and Desk finds the Mac's Tailscale address on its own. The picture still goes straight from your Mac to your phone, encrypted end to end.",
    tips: [
      "Install and sign in to Tailscale on both devices before you leave home, and check the Mac shows as connected.",
      "Keep the Mac plugged in and set to stay awake in Desk for Mac.",
      "Lower the picture quality on mobile data for a smoother session.",
    ],
    settings: [
      { label: "Network", value: "Tailscale on Mac and iPhone, same account" },
      { label: "Keep awake", value: "On" },
      { label: "Picture quality", value: "Lower on mobile data" },
    ],
    faqs: [
      {
        q: "Can I use Desk outside my home Wi-Fi?",
        a: "Yes. Install Tailscale on your Mac and your iPhone and sign in to the same account. Desk uses your Mac's Tailscale address automatically.",
      },
      {
        q: "Does my screen go through Desk's servers when I'm away?",
        a: "No. The picture and your input go directly between your devices, encrypted end to end. Desk's server only helps look up a Mac by its Desk ID and runs Emma.",
      },
      {
        q: "What is a Desk ID?",
        a: "A 9-digit number that identifies your Mac. You can find any of your Macs by its Desk ID; pairing still needs the code shown on that Mac.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "macbook-lid-closed",
    label: "MacBook with the lid closed",
    title: "Remote Desktop With the MacBook Lid Closed | Desk",
    description:
      "Control a MacBook with its lid closed from your iPhone. Keep it plugged in, turn on Desk's iPhone-sized display, and it stays reachable.",
    h1: "Remote desktop to a MacBook with the lid closed",
    intro:
      "Normally a MacBook sleeps when you close the lid, and with no screen open there's no desktop to share. Desk handles both: keep the MacBook plugged into power, turn on the iPhone-sized display in Desk for Mac, and choose the lid-closed keep-awake mode. Desk asks for your Mac password once to set it up.",
    tips: [
      "Keep the MacBook plugged into power while the lid is closed.",
      "Turn on the iPhone-sized display so macOS still has a desktop to show.",
      "Give it some airflow: a closed MacBook on a soft surface runs warmer.",
    ],
    settings: [
      { label: "Power", value: "Plugged in" },
      { label: "Keep awake", value: "Lid closed mode" },
      { label: "Display", value: "iPhone-sized display on" },
    ],
    faqs: [
      {
        q: "Can I close my MacBook's lid and still use Desk?",
        a: "Yes, while it's plugged into power. Turn on the iPhone-sized display in Desk so macOS keeps a desktop to show.",
      },
      {
        q: "Why does Desk ask for my password for lid-closed mode?",
        a: "Keeping a Mac awake with the lid closed changes a system power setting, which macOS only allows with an administrator password. If you cancel, the old mode stays.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "mac-tech-support",
    label: "AI Mac tech support",
    title: "AI Mac Tech Support From Your iPhone | Desk",
    description:
      "Emma, Desk's AI Mac tech, looks at your Mac, runs safe checks and proposes fixes you approve. Help with slow Macs, Wi-Fi, disk space and more.",
    h1: "AI Mac tech support, right inside your remote desktop",
    intro:
      "When your Mac misbehaves, describe the problem to Emma by text or on a voice call. Emma looks at the Mac's screen and system, runs read-only diagnostics, explains what it found and proposes fixes. Nothing that changes your Mac runs until you tap Run, admin steps ask for the Mac's password, and dangerous commands are blocked on the Mac itself.",
    tips: [
      "Be specific: \u201cSafari is slow since this morning\u201d gets a better first check than \u201cmy Mac is slow\u201d.",
      "Use the voice call when your hands are busy: Emma talks you through it out loud.",
      "For clicking jobs, like changing a setting in System Settings, Emma can hand the work to Autopilot while you watch.",
    ],
    settings: [
      { label: "Emma commands", value: "On (turn off any time in Desk for Mac)" },
      { label: "Free plan", value: "10 Emma messages a day" },
      { label: "Voice", value: "Call Emma from the Emma screen" },
    ],
    faqs: [
      {
        q: "What problems can Emma help with?",
        a: "Slow Macs, Wi-Fi drops, full disks, crashing apps and printers are the common ones. Emma runs diagnostics, explains the result and proposes fixes.",
      },
      {
        q: "Can Emma change my Mac without asking?",
        a: "No. Emma runs read-only checks on its own and asks before anything that changes your Mac. Commands that could erase data, disable security or read passwords are blocked.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "voice-control-mac",
    label: "Voice control for Mac",
    title: "Control Your Mac by Voice From iPhone | Desk",
    description:
      "Say \u201cOpen Safari\u201d or \u201cNew tab\u201d and Desk does it on your Mac, or dictate and Desk types it. Voice control and Autopilot from your iPhone.",
    h1: "Control your Mac by voice from your iPhone",
    intro:
      "Desk has two voice modes. Smart voice knows which app is in front on your Mac and turns what you say into actions, like \u201cOpen Safari\u201d or \u201cNew tab\u201d. Type only is pure dictation: talk, pause, and Desk types it on the Mac, with \u201cnew line\u201d and \u201cscratch that\u201d to edit. For longer jobs, start with \u201cAutopilot,\u201d and Desk does the steps while you watch.",
    tips: [
      "Use Type only for long messages and notes; use Smart voice for commands.",
      "Click into the text box on the Mac first so Desk knows where your words should go.",
      "Say \u201cstop\u201d at any point to stop Autopilot, or touch the screen to take over.",
    ],
    settings: [
      { label: "Voice mode", value: "Smart voice for commands, Type only for dictation" },
      { label: "Autopilot", value: "Start with \u201cAutopilot, \u2026\u201d" },
      { label: "Safety", value: "Asks before sending, posting, paying or deleting" },
    ],
    faqs: [
      {
        q: "Can I dictate text into my Mac from my iPhone?",
        a: "Yes. In Type only mode you talk, pause, and Desk types it on the Mac. Say \u201cnew line\u201d or \u201cscratch that\u201d to edit as you go.",
      },
      {
        q: "What is Autopilot?",
        a: "Say a job with a few steps, like \u201cfind flights to Lisbon in March\u201d, and Autopilot does it on your Mac one click at a time while you watch. It asks before sending, posting, paying or deleting, and never types passwords.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "iphone-as-mac-keyboard-trackpad",
    label: "iPhone as Mac keyboard & trackpad",
    title: "Use Your iPhone as a Mac Keyboard & Trackpad | Desk",
    description:
      "Turn your iPhone into a trackpad and full Mac keyboard with esc, ⌘, ⌥, arrows and fn. Great for a Mac hooked up to a TV. Free to start.",
    h1: "Use your iPhone as a Mac keyboard and trackpad",
    intro:
      "Hooked your Mac up to a TV or projector? Desk turns your iPhone into the remote: a large trackpad for the pointer and a real Mac keyboard with esc, tab, control, option, command, arrows and fn, so shortcuts work the way they do at your desk. The Mac's screen is still on your phone if you need a closer look.",
    tips: [
      "Use the shortcut row for the keys you press most, and open the full keyboard for everything else.",
      "Pair a Bluetooth keyboard to your iPhone or iPad and Desk passes it through to the Mac.",
      "Use Send clipboard and Get clipboard in session settings to move text between phone and Mac.",
    ],
    settings: [
      { label: "Keyboard", value: "Full Mac keyboard" },
      { label: "Clipboard", value: "Send / Get clipboard in session settings" },
      { label: "Quick actions", value: "Lock, display off, sleep Mac" },
    ],
    faqs: [
      {
        q: "Does Desk's keyboard have Mac keys like ⌘ and ⌥?",
        a: "Yes. Desk's on-screen keyboard has esc, tab, control, option, command, arrow keys and fn, laid out like a Mac keyboard.",
      },
      {
        q: "Can I copy text from my iPhone to my Mac?",
        a: "Yes. Use Send clipboard in session settings to put your iPhone's clipboard on the Mac, and Get clipboard to bring the Mac's back.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "work-from-home",
    label: "Working away from your desk",
    title: "Remote Desktop to Your Work Mac From Home | Desk",
    description:
      "Grab a file, answer a message or check a long export on your own Mac from your iPhone. Private, end-to-end encrypted remote access.",
    h1: "Reach your own Mac when you're away from your desk",
    intro:
      "Left a file on the Mac at the studio? Waiting for an export to finish? Desk lets you check in on your own Mac from your iPhone, do the small job, and get back to your day. Your screen goes straight from the Mac to your phone, end-to-end encrypted, and pairing needs the code shown on the Mac. If your Mac is managed by an employer, check their remote access policy first.",
    tips: [
      "Set up Tailscale on both devices before you need it, so the Mac is reachable from anywhere.",
      "Use Lock in session settings when you're done, so the Mac isn't left open.",
      "Add every Mac you use to one Desk app and switch between them from the home screen.",
    ],
    settings: [
      { label: "Network", value: "Tailscale for outside access" },
      { label: "When done", value: "Lock or Sleep the Mac from session settings" },
      { label: "Devices", value: "All your Macs in one app" },
    ],
    faqs: [
      {
        q: "Is Desk secure enough for my own work files?",
        a: "Your screen and input go directly between your devices, encrypted end to end with keys created when you pair. Pairing needs the code shown on your Mac.",
      },
      {
        q: "Can I use Desk with more than one Mac?",
        a: "Yes. Add as many Macs as you like and pick one from the home screen. One plan covers all of them.",
      },
    ],
    updated: "2026-12-19",
  },
  {
    slug: "couch-media-mac",
    label: "From the couch",
    title: "Control a Media Mac From the Couch | Desk",
    description:
      "Use your iPhone to control the Mac behind your TV: pick shows, adjust volume with shortcuts, sleep it when you're done. Free to start.",
    h1: "Control the Mac behind your TV from the couch",
    intro:
      "A Mac connected to a TV is great until you need a mouse. With Desk, your iPhone is the trackpad and keyboard, and you can see the Mac's screen on your phone too. Start a show, search for something, then tap Sleep when you're done for the night.",
    tips: [
      "Say \u201cOpen Safari\u201d in Smart voice mode instead of hunting for the Dock.",
      "Rotate your phone for a full-screen view of the Mac.",
      "Tap Sleep in session settings when you're done, and wake it again from Desk later.",
    ],
    settings: [
      { label: "Input", value: "Trackpad + Smart voice" },
      { label: "Picture quality", value: "Lower is fine: you're watching the TV" },
      { label: "Quick actions", value: "Sleep and wake from session settings" },
    ],
    faqs: [
      {
        q: "Can I put my Mac to sleep from my iPhone?",
        a: "Yes. Tap Sleep in Desk's session settings. When you're back, wake it from Desk and type your password with the Desk keyboard.",
      },
      {
        q: "Do I need the same Wi-Fi?",
        a: "At home, yes, Desk finds the Mac on your Wi-Fi automatically. With Tailscale on both devices it works from anywhere.",
      },
    ],
    updated: "2026-12-19",
  },
];

export function findUseCase(slug: string) {
  return USE_CASES.find((u) => u.slug === slug);
}
