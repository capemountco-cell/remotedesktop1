import { createFileRoute, notFound } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import {
  CARD,
  Crumbs,
  CtaBand,
  Eyebrow,
  GetDeskCta,
  H1,
  Muted,
  PROSE,
  TRUST_LINE,
} from "@/components/site/ui";
import { findLiveGuide, liveGuides } from "@/content/guides";
import { articleSchema, breadcrumbSchema, howToSchema, pageHead } from "@/lib/seo";

export const Route = createFileRoute("/guides/$slug")({
  // Scheduled guides 404 until their publish day.
  loader: ({ params }) => {
    const guide = findLiveGuide(params.slug);
    if (!guide) throw notFound();
    return { guide };
  },
  head: ({ loaderData }) => {
    const g = loaderData?.guide;
    if (!g)
      return { meta: [{ title: "Page not found | Desk" }, { name: "robots", content: "noindex" }] };
    const path = `/guides/${g.slug}`;
    const steps = g.sections.flatMap((s) => s.steps ?? []);
    return pageHead({
      title: g.title,
      description: g.description,
      path,
      type: "article",
      schema: [
        articleSchema({
          headline: g.h1,
          description: g.description,
          path,
          datePublished: g.published,
          dateModified: g.updated,
        }),
        ...(steps.length >= 2
          ? [
              howToSchema({
                name: g.h1,
                description: g.summary,
                steps: steps.map((text, i) => ({ name: `Step ${i + 1}`, text })),
              }),
            ]
          : []),
        breadcrumbSchema([
          { name: "Home", path: "/" },
          { name: "Guides", path: "/guides" },
          { name: g.h1, path },
        ]),
      ],
    });
  },
  component: GuidePage,
});

function GuidePage() {
  const { guide: g } = Route.useLoaderData();
  const crumbs = [
    { name: "Home", path: "/" },
    { name: "Guides", path: "/guides" },
    { name: g.h1, path: `/guides/${g.slug}` },
  ];
  const more = liveGuides()
    .filter((x) => x.slug !== g.slug)
    .slice(0, 6);
  return (
    <PageShell>
      <article className="mx-auto max-w-3xl px-5 pb-12 pt-10 md:pt-16">
        <Crumbs items={crumbs} />
        <h1 className={`mt-6 ${H1}`}>{g.h1}</h1>
        <p className="mt-3 font-mono text-[12px] text-g-ter">
          <time dateTime={g.published}>{g.published}</time>
          {g.updated && g.updated !== g.published && <> · updated {g.updated}</>}
        </p>
        <p className="mt-6 text-[19px] leading-relaxed text-g-text">{g.summary}</p>

        {g.sections.map((s) => (
          <section key={s.h2} className="mt-10">
            <h2 className="text-[26px] font-light tracking-[-0.025em] text-g-text">{s.h2}</h2>
            {s.paras?.map((p) => (
              <p key={p} className={`mt-4 ${PROSE}`}>
                {p}
              </p>
            ))}
            {s.steps && (
              <ol className="mt-5 list-decimal space-y-3 pl-6 text-[15.5px] leading-relaxed text-g-sub marker:font-mono marker:text-[12px] marker:text-g-ter">
                {s.steps.map((st) => (
                  <li key={st} className="pl-1">
                    {st}
                  </li>
                ))}
              </ol>
            )}
            {s.list && (
              <ul className="mt-5 list-disc space-y-2.5 pl-6 text-[15.5px] leading-relaxed text-g-sub marker:text-g-ter">
                {s.list.map((it) => (
                  <li key={it} className="pl-1">
                    {it}
                  </li>
                ))}
              </ul>
            )}
          </section>
        ))}

        <div className={`${CARD} mt-12 p-7`}>
          <p className="text-[17px] text-g-text">Do it with Desk.</p>
          <p className="mt-2 text-[14.5px] text-g-sub">
            Control your Mac from your iPhone: trackpad, Mac keyboard, voice and an AI Mac tech.
          </p>
          <GetDeskCta className="mt-6" />
          <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
        </div>
      </article>

      {more.length > 0 && (
        <section className="mx-auto max-w-3xl px-5 pb-4">
          <Eyebrow>More guides</Eyebrow>
          <ul className={`${CARD} mt-5 divide-y divide-white/[0.07] px-5`}>
            {more.map((m) => (
              <li key={m.slug}>
                <a
                  href={`/guides/${m.slug}`}
                  className="flex min-h-12 items-center text-[14.5px] text-g-sub transition hover:text-g-text"
                >
                  {m.h1}
                </a>
              </li>
            ))}
          </ul>
        </section>
      )}

      <CtaBand
        title={
          <>
            Your Mac, <Muted>in your hands.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
