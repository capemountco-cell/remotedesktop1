import { createFileRoute } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import {
  CARD,
  Crumbs,
  CtaBand,
  GetDeskCta,
  H1,
  Muted,
  PROSE,
  TRUST_LINE,
} from "@/components/site/ui";
import { USE_CASES } from "@/content/useCases";
import { absUrl, breadcrumbSchema, pageHead } from "@/lib/seo";

const PATH = "/remote-desktop";
const CRUMBS = [
  { name: "Home", path: "/" },
  { name: "Remote desktop", path: PATH },
];

export const Route = createFileRoute("/remote-desktop/")({
  head: () =>
    pageHead({
      title: "Remote Desktop for Mac: Every Way to Use It | Desk",
      description:
        "Remote desktop for your Mac from iPhone or iPad: headless Mac minis, closed MacBooks, voice control, AI tech support and access from anywhere.",
      path: PATH,
      schema: [
        breadcrumbSchema(CRUMBS),
        {
          "@context": "https://schema.org",
          "@type": "ItemList",
          name: "Remote desktop for Mac use cases",
          itemListElement: USE_CASES.map((u, i) => ({
            "@type": "ListItem",
            position: i + 1,
            name: u.h1,
            url: absUrl(`/remote-desktop/${u.slug}`),
          })),
        },
      ],
    }),
  component: Hub,
});

function Hub() {
  return (
    <PageShell>
      <section className="mx-auto max-w-6xl px-5 pb-12 pt-10 md:pt-16">
        <Crumbs items={CRUMBS} />
        <h1 className={`mt-6 max-w-3xl ${H1}`}>
          Remote desktop for your Mac. <Muted>However you use it.</Muted>
        </h1>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>
          Desk turns your iPhone or iPad into a remote desktop for your Mac. Pick what you want to
          do for tips, the right settings and answers to the questions people ask most.
        </p>
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
      </section>
      <section className="mx-auto max-w-6xl px-5 pb-8">
        <ul className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {USE_CASES.map((u) => (
            <li key={u.slug}>
              <a
                href={`/remote-desktop/${u.slug}`}
                className={`${CARD} flex h-full flex-col p-6 transition hover:border-white/[0.16]`}
              >
                <span className="font-mono text-[12px] text-g-ter">{u.label}</span>
                <h2 className="mt-3 text-[18px] font-medium leading-snug tracking-tight text-g-text">
                  {u.h1}
                </h2>
                <p className="mt-2 text-[14px] leading-relaxed text-g-sub">{u.description}</p>
              </a>
            </li>
          ))}
        </ul>
      </section>
      <CtaBand
        title={
          <>
            One app. <Muted>Every way you use your Mac.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
