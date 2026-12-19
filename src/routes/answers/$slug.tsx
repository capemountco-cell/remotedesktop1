import { createFileRoute, notFound } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import {
  CARD,
  Crumbs,
  CtaBand,
  Eyebrow,
  FaqList,
  GetDeskCta,
  H1,
  Muted,
  PROSE,
  TRUST_LINE,
} from "@/components/site/ui";
import { ANSWERS, findAnswer } from "@/content/answers";
import { breadcrumbSchema, faqSchema, pageHead } from "@/lib/seo";

export const Route = createFileRoute("/answers/$slug")({
  loader: ({ params }) => {
    const answer = findAnswer(params.slug);
    if (!answer) throw notFound();
    return { answer };
  },
  head: ({ loaderData }) => {
    const a = loaderData?.answer;
    if (!a)
      return { meta: [{ title: "Page not found | Desk" }, { name: "robots", content: "noindex" }] };
    const path = `/answers/${a.slug}`;
    return pageHead({
      title: a.title,
      description: a.description,
      path,
      schema: [
        // The main question first, with the same direct answer that opens the page.
        faqSchema([{ q: a.question, a: [a.answer, ...a.body].join(" ") }, ...a.faqs]),
        breadcrumbSchema([
          { name: "Home", path: "/" },
          { name: "Answers", path: "/answers" },
          { name: a.question, path },
        ]),
      ],
    });
  },
  component: AnswerPage,
});

function AnswerPage() {
  const { answer: a } = Route.useLoaderData();
  const crumbs = [
    { name: "Home", path: "/" },
    { name: "Answers", path: "/answers" },
    { name: a.question, path: `/answers/${a.slug}` },
  ];
  const more = ANSWERS.filter((x) => x.slug !== a.slug);
  return (
    <PageShell>
      <article className="mx-auto max-w-3xl px-5 pb-12 pt-10 md:pt-16">
        <Crumbs items={crumbs} />
        <h1 className={`mt-6 ${H1}`}>{a.question}</h1>
        <p className="mt-6 text-[20px] leading-relaxed text-g-text">{a.answer}</p>
        {a.body.map((p) => (
          <p key={p} className={`mt-5 ${PROSE}`}>
            {p}
          </p>
        ))}
        <p className="mt-6 font-mono text-[12px] text-g-ter">Updated {a.updated}</p>
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>

        {a.faqs.length > 0 && (
          <section className="mt-14">
            <Eyebrow>Related questions</Eyebrow>
            <div className="mt-5">
              <FaqList faqs={a.faqs} />
            </div>
          </section>
        )}

        <section className="mt-12">
          <Eyebrow>Read next</Eyebrow>
          <ul className="mt-4 flex flex-wrap gap-2">
            {a.related.map(([label, href]) => (
              <li key={href}>
                <a
                  href={href}
                  className="inline-flex min-h-11 items-center rounded-full border border-white/10 bg-g-raised px-4 text-[14px] text-g-text transition hover:bg-[#2a2a2e]"
                >
                  {label}
                </a>
              </li>
            ))}
          </ul>
        </section>
      </article>

      <section className="mx-auto max-w-3xl px-5 pb-4">
        <Eyebrow>More answers</Eyebrow>
        <ul className={`${CARD} mt-5 divide-y divide-white/[0.07] px-5`}>
          {more.map((m) => (
            <li key={m.slug}>
              <a
                href={`/answers/${m.slug}`}
                className="flex min-h-12 items-center text-[14.5px] text-g-sub transition hover:text-g-text"
              >
                {m.question}
              </a>
            </li>
          ))}
        </ul>
      </section>

      <CtaBand
        title={
          <>
            See for yourself. <Muted>It's free to start.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
