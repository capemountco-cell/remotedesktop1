import { createFileRoute } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import { CARD, Crumbs, CtaBand, H1, Muted, PROSE } from "@/components/site/ui";
import { ANSWERS } from "@/content/answers";
import { breadcrumbSchema, faqSchema, pageHead } from "@/lib/seo";

const PATH = "/answers";
const CRUMBS = [
  { name: "Home", path: "/" },
  { name: "Answers", path: PATH },
];

export const Route = createFileRoute("/answers/")({
  head: () =>
    pageHead({
      title: "Desk Remote Desktop: Questions Answered | Desk",
      description:
        "Straight answers about Desk: is it free, is it safe, does it need the same Wi-Fi, is it on the App Store, and more.",
      path: PATH,
      schema: [
        breadcrumbSchema(CRUMBS),
        faqSchema(ANSWERS.map((a) => ({ q: a.question, a: a.answer }))),
      ],
    }),
  component: AnswersHub,
});

function AnswersHub() {
  return (
    <PageShell>
      <section className="mx-auto max-w-3xl px-5 pb-12 pt-10 md:pt-16">
        <Crumbs items={CRUMBS} />
        <h1 className={`mt-6 ${H1}`}>
          Desk questions. <Muted>Straight answers.</Muted>
        </h1>
        <p className={`mt-6 ${PROSE}`}>
          The questions people ask most about Desk, each answered in the first sentence.
        </p>
        <ul className="mt-10 space-y-3">
          {ANSWERS.map((a) => (
            <li key={a.slug}>
              <a
                href={`/answers/${a.slug}`}
                className={`${CARD} block p-6 transition hover:border-white/[0.16]`}
              >
                <h2 className="text-[18px] font-medium tracking-tight text-g-text">{a.question}</h2>
                <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{a.answer}</p>
              </a>
            </li>
          ))}
        </ul>
      </section>
      <CtaBand
        title={
          <>
            Still curious? <Muted>Try it free.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
