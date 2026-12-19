import { createFileRoute } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import { CARD, Crumbs, CtaBand, H1, Muted, PROSE } from "@/components/site/ui";
import { liveGuides } from "@/content/guides";
import { absUrl, breadcrumbSchema, pageHead } from "@/lib/seo";

const PATH = "/guides";
const CRUMBS = [
  { name: "Home", path: "/" },
  { name: "Guides", path: PATH },
];

export const Route = createFileRoute("/guides/")({
  head: () =>
    pageHead({
      title: "Remote Desktop Guides for Mac & iPhone | Desk",
      description:
        "How-to guides for controlling, setting up and fixing a Mac from your iPhone: Tailscale, headless Mac minis, closed MacBooks, shortcuts and more.",
      path: PATH,
      schema: [
        breadcrumbSchema(CRUMBS),
        {
          "@context": "https://schema.org",
          "@type": "ItemList",
          name: "Remote desktop guides",
          itemListElement: liveGuides().map((g, i) => ({
            "@type": "ListItem",
            position: i + 1,
            name: g.h1,
            url: absUrl(`/guides/${g.slug}`),
          })),
        },
      ],
    }),
  component: GuidesHub,
});

function GuidesHub() {
  const guides = liveGuides();
  return (
    <PageShell>
      <section className="mx-auto max-w-3xl px-5 pb-12 pt-10 md:pt-16">
        <Crumbs items={CRUMBS} />
        <h1 className={`mt-6 ${H1}`}>
          Remote desktop guides. <Muted>For Mac and iPhone.</Muted>
        </h1>
        <p className={`mt-6 ${PROSE}`}>
          Practical how-tos for using, setting up and fixing your Mac from your iPhone. New guides
          are added regularly.
        </p>
        <ul className="mt-10 space-y-3">
          {guides.map((g) => (
            <li key={g.slug}>
              <a
                href={`/guides/${g.slug}`}
                className={`${CARD} block p-6 transition hover:border-white/[0.16]`}
              >
                <span className="font-mono text-[12px] text-g-ter">{g.published}</span>
                <h2 className="mt-2 text-[18px] font-medium tracking-tight text-g-text">{g.h1}</h2>
                <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{g.summary}</p>
              </a>
            </li>
          ))}
        </ul>
      </section>
      <CtaBand
        title={
          <>
            Try it on your Mac. <Muted>Free to start.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
