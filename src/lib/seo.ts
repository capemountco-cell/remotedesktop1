/**
 * SEO helpers shared by every public page. SITE_URL is the one live domain: every canonical,
 * og:url, sitemap entry and JSON-LD id points at it, whichever host served the page.
 */
export const SITE_URL = "https://d-e-s-k.net";

/** Kept as a function so call sites read the same as before. */
export const siteUrl = () => SITE_URL;

export const BRAND = "Desk";
export const BRAND_TAGLINE = "Remote desktop for your Mac, from your iPhone";
export const OG_IMAGE_PATH = "/screens/session.webp";

export function absUrl(path: string) {
  if (/^https?:\/\//.test(path)) return path;
  return `${siteUrl()}${path.startsWith("/") ? path : `/${path}`}`;
}

/** link rel=canonical + og:url for a path. */
export function canonical(path: string) {
  const href = absUrl(path);
  return {
    links: [{ rel: "canonical", href }],
    meta: [{ property: "og:url", content: href }],
  };
}

/** A JSON-LD <script> for head().scripts. */
export function jsonLd(obj: unknown) {
  return {
    type: "application/ld+json",
    children: JSON.stringify(obj).replace(/</g, "\\u003c"),
  };
}

export type PageSeo = {
  /** Under 60 characters, "Primary keyword | Desk". */
  title: string;
  /** Under 155 characters, with the main benefit. */
  description: string;
  path: string;
  image?: string;
  imageAlt?: string;
  type?: "website" | "article";
  noindex?: boolean;
  schema?: unknown[];
};

/** Everything a page's head() needs: title, description, canonical, Open Graph, Twitter, JSON-LD. */
export function pageHead(p: PageSeo) {
  const c = canonical(p.path);
  const image = absUrl(p.image ?? OG_IMAGE_PATH);
  return {
    meta: [
      { title: p.title },
      { name: "description", content: p.description },
      ...(p.noindex ? [{ name: "robots", content: "noindex, nofollow" }] : []),
      { property: "og:site_name", content: BRAND },
      { property: "og:type", content: p.type ?? "website" },
      { property: "og:title", content: p.title },
      { property: "og:description", content: p.description },
      { property: "og:image", content: image },
      {
        property: "og:image:alt",
        content:
          p.imageAlt ?? "Desk on iPhone: a Mac's screen on top, a trackpad and shortcut keys below",
      },
      { name: "twitter:title", content: p.title },
      { name: "twitter:description", content: p.description },
      { name: "twitter:image", content: image },
      ...c.meta,
    ],
    links: c.links,
    scripts: (p.schema ?? []).map(jsonLd),
  };
}

/* ---------- Schema.org builders ---------- */

export const PRICES = {
  monthly: "4.99",
  yearly: "29.99",
  pass: "0.99",
} as const;

export function organizationSchema() {
  return {
    "@context": "https://schema.org",
    "@type": "Organization",
    "@id": `${siteUrl()}/#organization`,
    name: BRAND,
    url: `${siteUrl()}/`,
    logo: absUrl("/desk-icon.png"),
  };
}

export function websiteSchema() {
  return {
    "@context": "https://schema.org",
    "@type": "WebSite",
    "@id": `${siteUrl()}/#website`,
    name: BRAND,
    alternateName: "Desk Remote Desktop",
    url: `${siteUrl()}/`,
    publisher: { "@id": `${siteUrl()}/#organization` },
    inLanguage: "en",
  };
}

/** Prices match the Pricing section on the home page; the free plan matches the in-app usage screen. */
export function softwareSchema() {
  return {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    "@id": `${siteUrl()}/#app`,
    name: "Desk",
    alternateName: "Desk Remote Desktop",
    applicationCategory: "UtilitiesApplication",
    operatingSystem: "macOS 14 or later, iOS 17 or later, iPadOS 17 or later",
    description:
      "Desk is a remote desktop app that lets you control your Mac from your iPhone or iPad, with a trackpad, a full Mac keyboard, voice control, Autopilot and Emma, an AI Mac tech.",
    url: `${siteUrl()}/`,
    image: absUrl(OG_IMAGE_PATH),
    publisher: { "@id": `${siteUrl()}/#organization` },
    offers: [
      {
        "@type": "Offer",
        name: "Free plan: 30 minutes of remote control and 10 Emma messages a day",
        price: "0",
        priceCurrency: "USD",
      },
      {
        "@type": "Offer",
        name: "Desk Unlimited, monthly",
        price: PRICES.monthly,
        priceCurrency: "USD",
      },
      {
        "@type": "Offer",
        name: "Desk Unlimited, yearly",
        price: PRICES.yearly,
        priceCurrency: "USD",
      },
      { "@type": "Offer", name: "24-hour pass", price: PRICES.pass, priceCurrency: "USD" },
    ],
  };
}

export type Faq = { q: string; a: string };

export function faqSchema(faqs: Faq[]) {
  return {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faqs.map((f) => ({
      "@type": "Question",
      name: f.q,
      acceptedAnswer: { "@type": "Answer", text: f.a },
    })),
  };
}

export function breadcrumbSchema(items: { name: string; path: string }[]) {
  return {
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    itemListElement: items.map((it, i) => ({
      "@type": "ListItem",
      position: i + 1,
      name: it.name,
      item: absUrl(it.path),
    })),
  };
}

export function howToSchema(opts: {
  name: string;
  description: string;
  totalTime?: string;
  steps: { name: string; text: string }[];
}) {
  return {
    "@context": "https://schema.org",
    "@type": "HowTo",
    name: opts.name,
    description: opts.description,
    ...(opts.totalTime ? { totalTime: opts.totalTime } : {}),
    tool: [
      { "@type": "HowToTool", name: "Desk for Mac" },
      { "@type": "HowToTool", name: "Desk for iPhone" },
    ],
    step: opts.steps.map((s, i) => ({
      "@type": "HowToStep",
      position: i + 1,
      name: s.name,
      text: s.text,
    })),
  };
}

export function articleSchema(opts: {
  headline: string;
  description: string;
  path: string;
  datePublished: string;
  dateModified?: string | undefined;
}) {
  return {
    "@context": "https://schema.org",
    "@type": "Article",
    headline: opts.headline,
    description: opts.description,
    mainEntityOfPage: absUrl(opts.path),
    image: absUrl(OG_IMAGE_PATH),
    datePublished: opts.datePublished,
    dateModified: opts.dateModified ?? opts.datePublished,
    author: { "@id": `${siteUrl()}/#organization` },
    publisher: { "@id": `${siteUrl()}/#organization` },
  };
}
