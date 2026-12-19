import { Link } from "@tanstack/react-router";
import { Menu, X } from "lucide-react";
import { useState, type ReactNode } from "react";

import { ANSWERS } from "@/content/answers";
import { liveGuides } from "@/content/guides";
import { USE_CASES } from "@/content/useCases";
import { BTN_PRIMARY, Logo } from "./ui";

const NAV: [string, string][] = [
  ["How it works", "/how-it-works"],
  ["Why Desk", "/why-desk"],
  ["Use cases", "/remote-desktop"],
  ["Guides", "/guides"],
  ["Pricing", "/#pricing"],
];

/** Header for content pages. The home page keeps its own in-page nav. */
export function SiteHeader() {
  const [open, setOpen] = useState(false);
  return (
    <header className="sticky top-0 z-30 border-b border-white/[0.06] bg-g-bg/80 backdrop-blur-xl">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between px-5">
        <Link to="/" className="flex items-center gap-2.5" aria-label="Desk home">
          <Logo />
          <span className="text-lg font-medium tracking-tight">Desk</span>
        </Link>
        <nav className="hidden items-center gap-7 text-[14px] text-g-sub md:flex">
          {NAV.map(([label, href]) => (
            <a key={href} href={href} className="transition hover:text-g-text">
              {label}
            </a>
          ))}
        </nav>
        <div className="flex items-center gap-2">
          <button
            className="flex h-11 w-11 items-center justify-center rounded-full text-g-text md:hidden"
            aria-label={open ? "Close menu" : "Open menu"}
            aria-expanded={open}
            onClick={() => setOpen(!open)}
          >
            {open ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
          </button>
          <a href="/#download" className={BTN_PRIMARY}>
            Get Desk
          </a>
        </div>
      </div>
      {open && (
        <nav className="border-t border-white/[0.07] bg-g-alt px-5 pb-4 md:hidden">
          {NAV.map(([label, href]) => (
            <a
              key={href}
              href={href}
              onClick={() => setOpen(false)}
              className="flex min-h-11 items-center border-b border-white/[0.05] text-[17px] text-g-text last:border-0"
            >
              {label}
            </a>
          ))}
        </nav>
      )}
    </header>
  );
}

function FooterCol({ title, links }: { title: string; links: [string, string][] }) {
  return (
    <div>
      <p className="font-mono text-[11.5px] uppercase tracking-[0.12em] text-g-ter">{title}</p>
      <ul className="mt-3 space-y-1">
        {links.map(([label, href]) => (
          <li key={href}>
            <a
              href={href}
              className="inline-flex min-h-9 items-center text-[13.5px] text-g-sub transition hover:text-g-text"
            >
              {label}
            </a>
          </li>
        ))}
      </ul>
    </div>
  );
}

/** Site-wide footer: links every How it works, Why, answer, use-case and guide page. */
export function SiteFooter() {
  const guides = liveGuides().slice(0, 8);
  return (
    <footer className="border-t border-white/[0.06]">
      <div className="mx-auto max-w-6xl px-5 py-14">
        <div className="grid gap-10 sm:grid-cols-2 lg:grid-cols-4">
          <FooterCol
            title="Desk"
            links={[
              ["Home", "/"],
              ["How it works", "/how-it-works"],
              ["Why Desk", "/why-desk"],
              ["Pricing", "/#pricing"],
              ["Download", "/#download"],
              ["FAQ", "/#faq"],
            ]}
          />
          <FooterCol
            title="Remote desktop for"
            links={[
              ["All use cases", "/remote-desktop"],
              ...USE_CASES.map((u): [string, string] => [u.label, `/remote-desktop/${u.slug}`]),
            ]}
          />
          <FooterCol
            title="Answers"
            links={[
              ["All answers", "/answers"],
              ...ANSWERS.map((a): [string, string] => [a.question, `/answers/${a.slug}`]),
            ]}
          />
          <FooterCol
            title="Guides"
            links={[
              ["All guides", "/guides"],
              ...guides.map((g): [string, string] => [
                g.h1.replace(/^How to /, "").replace(/^./, (c) => c.toUpperCase()),
                `/guides/${g.slug}`,
              ]),
            ]}
          />
        </div>
        <div className="mt-12 flex flex-col items-center justify-between gap-4 border-t border-white/[0.06] pt-8 font-mono text-[12px] text-g-ter sm:flex-row">
          <div className="flex items-center gap-2.5">
            <Logo className="h-6 w-6" />
            <span className="font-sans text-[14px] font-medium text-g-text">Desk</span>
            <span>· Remote desktop for your Mac, in your hands.</span>
          </div>
          <span>© {new Date().getFullYear()} Desk</span>
        </div>
      </div>
    </footer>
  );
}

/** Layout for every content page: header, main, footer, on the Graphite background. */
export function PageShell({ children }: { children: ReactNode }) {
  return (
    <div className="min-h-screen bg-g-bg text-g-text antialiased">
      <SiteHeader />
      <main>{children}</main>
      <SiteFooter />
    </div>
  );
}
