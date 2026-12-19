import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";

import type { Faq } from "@/lib/seo";

/* ---------- Graphite design primitives (shared by the home page and content pages) ---------- */

export const CARD = "rounded-[18px] border border-white/[0.07] bg-g-card";
export const H2 =
  "text-[34px] font-light leading-[1.08] tracking-[-0.035em] text-g-text sm:text-[46px]";
export const H1 =
  "text-[40px] font-light leading-[1.04] tracking-[-0.04em] text-g-text sm:text-[56px]";
export const BTN_PRIMARY =
  "inline-flex min-h-11 items-center justify-center gap-2 rounded-full bg-g-text px-6 text-[15px] font-medium text-g-bg transition hover:bg-white";
export const BTN_SECONDARY =
  "inline-flex min-h-11 items-center justify-center gap-2 rounded-full border border-white/10 bg-g-raised px-6 text-[15px] font-medium text-g-text transition hover:bg-[#2a2a2e]";
export const PROSE = "text-[16px] leading-relaxed text-g-sub";

export type Tone = "yellow" | "green" | "blue" | "pink" | "purple";
export const TONE: Record<Tone, string> = {
  yellow: "text-g-yellow",
  green: "text-g-green",
  blue: "text-g-blue",
  pink: "text-g-pink",
  purple: "text-g-purple",
};

export function Dot({ tone, className = "" }: { tone: Tone; className?: string }) {
  return <span aria-hidden className={`status-dot ${TONE[tone]} ${className}`} />;
}

export function Eyebrow({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <p className={`font-mono text-[12px] uppercase tracking-[0.12em] text-g-ter ${className}`}>
      {children}
    </p>
  );
}

export function Muted({ children }: { children: ReactNode }) {
  return <span className="text-g-ter">{children}</span>;
}

export function Logo({ className = "h-8 w-8" }: { className?: string }) {
  return <img src="/desk-icon.png" alt="" className={`${className} rounded-[22%]`} />;
}

/** Collapsed FAQ list using <details>, so answers stay in the HTML for crawlers. */
export function FaqList({ faqs }: { faqs: Faq[] }) {
  return (
    <div className={`${CARD} divide-y divide-white/[0.07] px-6`}>
      {faqs.map(({ q, a }) => (
        <details key={q} className="group py-4">
          <summary className="flex min-h-11 cursor-pointer list-none items-center justify-between text-[16px] font-medium text-g-text [&::-webkit-details-marker]:hidden">
            {q}
            <span
              aria-hidden
              className="ml-4 flex h-7 w-7 shrink-0 items-center justify-center rounded-lg border border-white/10 bg-g-raised font-mono text-[14px] text-g-sub transition group-open:rotate-45"
            >
              +
            </span>
          </summary>
          <p className="mt-2 pb-1 text-[14.5px] leading-relaxed text-g-sub">{a}</p>
        </details>
      ))}
    </div>
  );
}

/** Small breadcrumb trail, matching the BreadcrumbList JSON-LD on the page. */
export function Crumbs({ items }: { items: { name: string; path: string }[] }) {
  return (
    <nav aria-label="Breadcrumb" className="font-mono text-[12px] text-g-ter">
      <ol className="flex flex-wrap items-center gap-1.5">
        {items.map((it, i) => (
          <li key={it.path} className="flex items-center gap-1.5">
            {i > 0 && <span aria-hidden>/</span>}
            {i < items.length - 1 ? (
              <a href={it.path} className="hover:text-g-text">
                {it.name}
              </a>
            ) : (
              <span className="text-g-sub" aria-current="page">
                {it.name}
              </span>
            )}
          </li>
        ))}
      </ol>
    </nav>
  );
}

/** The trust line under CTAs. Kept factual: matches the Pricing section on the home page. */
export const TRUST_LINE = "Free plan · 30 min a day · no card needed · Mac + iPhone";

/** The big call to action into the product: download Desk for Mac. */
export function GetDeskCta({ className = "" }: { className?: string }) {
  return (
    <div className={`flex flex-wrap items-center gap-3 ${className}`}>
      <Link to="/" hash="download" className={`${BTN_PRIMARY} h-12 px-7 text-base`}>
        Get Desk for Mac
      </Link>
      <Link to="/how-it-works" className={`${BTN_SECONDARY} h-12 text-base`}>
        How it works
      </Link>
    </div>
  );
}

export function CtaBand({ title, body }: { title: ReactNode; body?: string }) {
  return (
    <section className="px-3 py-16 sm:px-5">
      <div className="mx-auto max-w-6xl rounded-[24px] border border-white/[0.07] bg-g-alt px-6 py-12 sm:px-12">
        <h2 className={H2}>{title}</h2>
        {body && <p className={`mt-4 max-w-xl ${PROSE}`}>{body}</p>}
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
      </div>
    </section>
  );
}
