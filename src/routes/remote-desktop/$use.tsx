import { createFileRoute, notFound } from "@tanstack/react-router";

import { PageShell } from "@/components/site/SiteChrome";
import {
  CARD,
  Crumbs,
  CtaBand,
  Dot,
  Eyebrow,
  FaqList,
  GetDeskCta,
  H1,
  H2,
  Muted,
  PROSE,
  TRUST_LINE,
  type Tone,
} from "@/components/site/ui";
import { findUseCase, USE_CASES } from "@/content/useCases";
import { breadcrumbSchema, faqSchema, howToSchema, pageHead } from "@/lib/seo";

const TONES: Tone[] = ["blue", "yellow", "green"];

/** The same short setup for every use case; matches /how-it-works. */
const HOW_TO = [
  {
    name: "Install Desk for Mac",
    text: "Download Desk for Mac and open it. Plug in your iPhone and it installs Desk on your iPhone for you.",
  },
  {
    name: "Allow two permissions",
    text: "Allow Screen Recording and Accessibility on the Mac when Desk asks.",
  },
  {
    name: "Pair with one code",
    text: "On your iPhone, tap Add a Mac and scan the QR code on your Mac, or type the Desk ID and pairing code.",
  },
];

export const Route = createFileRoute("/remote-desktop/$use")({
  loader: ({ params }) => {
    const useCase = findUseCase(params.use);
    if (!useCase) throw notFound();
    return { useCase };
  },
  head: ({ loaderData }) => {
    const u = loaderData?.useCase;
    if (!u)
      return { meta: [{ title: "Page not found | Desk" }, { name: "robots", content: "noindex" }] };
    const path = `/remote-desktop/${u.slug}`;
    return pageHead({
      title: u.title,
      description: u.description,
      path,
      schema: [
        breadcrumbSchema([
          { name: "Home", path: "/" },
          { name: "Remote desktop", path: "/remote-desktop" },
          { name: u.label, path },
        ]),
        howToSchema({
          name: `How to set up Desk: ${u.h1.toLowerCase()}`,
          description: u.intro.split(". ")[0] + ".",
          steps: HOW_TO,
        }),
        faqSchema(u.faqs),
      ],
    });
  },
  component: UseCasePage,
});

function UseCasePage() {
  const { useCase: u } = Route.useLoaderData();
  const path = `/remote-desktop/${u.slug}`;
  const crumbs = [
    { name: "Home", path: "/" },
    { name: "Remote desktop", path: "/remote-desktop" },
    { name: u.label, path },
  ];
  const others = USE_CASES.filter((x) => x.slug !== u.slug);
  return (
    <PageShell>
      <section className="mx-auto max-w-6xl px-5 pb-14 pt-10 md:pt-16">
        <Crumbs items={crumbs} />
        <h1 className={`mt-6 max-w-3xl ${H1}`}>{u.h1}</h1>
        <p className={`mt-6 max-w-2xl ${PROSE}`}>{u.intro}</p>
        <GetDeskCta className="mt-8" />
        <p className="mt-4 font-mono text-[12px] text-g-ter">{TRUST_LINE}</p>
      </section>

      <section className="mx-auto max-w-6xl px-5 pb-16">
        <div className="grid gap-3 lg:grid-cols-[2fr_1fr]">
          <div className={`${CARD} p-7`}>
            <Eyebrow>Tips</Eyebrow>
            <ul className="mt-5 space-y-4">
              {u.tips.map((t, i) => (
                <li
                  key={t}
                  className="flex items-start gap-3 text-[15px] leading-relaxed text-g-text/90"
                >
                  <Dot tone={TONES[i % TONES.length] ?? "blue"} className="mt-[8px]" />
                  {t}
                </li>
              ))}
            </ul>
          </div>
          <div className={`${CARD} p-7`}>
            <Eyebrow>Recommended settings</Eyebrow>
            <dl className="mt-5 space-y-4">
              {u.settings.map((s) => (
                <div key={s.label}>
                  <dt className="font-mono text-[12px] text-g-ter">{s.label}</dt>
                  <dd className="mt-1 text-[14.5px] text-g-text">{s.value}</dd>
                </div>
              ))}
            </dl>
          </div>
        </div>
      </section>

      <section className="border-y border-white/[0.05] bg-g-alt">
        <div className="mx-auto max-w-6xl px-5 py-16">
          <Eyebrow>How to</Eyebrow>
          <h2 className={`mt-4 ${H2}`}>
            Set it up <Muted>in three steps.</Muted>
          </h2>
          <ol className="mt-8 grid gap-3 md:grid-cols-3">
            {HOW_TO.map((s, i) => (
              <li key={s.name} className={`${CARD} p-7`}>
                <span className="font-mono text-[12px] text-g-ter">
                  {String(i + 1).padStart(2, "0")} / 03
                </span>
                <h3 className="mt-5 text-[19px] font-light tracking-[-0.02em]">{s.name}</h3>
                <p className="mt-2 text-[14.5px] leading-relaxed text-g-sub">{s.text}</p>
              </li>
            ))}
          </ol>
          <p className="mt-6 text-[14.5px] text-g-sub">
            Full walkthrough:{" "}
            <a
              href="/how-it-works"
              className="text-g-text underline decoration-white/30 underline-offset-4"
            >
              how Desk works
            </a>
            .
          </p>
        </div>
      </section>

      <section className="mx-auto max-w-3xl px-5 py-16">
        <Eyebrow>FAQ</Eyebrow>
        <h2 className={`mt-4 ${H2}`}>
          Questions. <Muted>Answered.</Muted>
        </h2>
        <div className="mt-8">
          <FaqList faqs={u.faqs} />
        </div>
      </section>

      <section className="mx-auto max-w-6xl px-5 pb-4">
        <Eyebrow>More ways to use Desk</Eyebrow>
        <ul className="mt-5 grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
          {others.map((o) => (
            <li key={o.slug}>
              <a
                href={`/remote-desktop/${o.slug}`}
                className={`${CARD} flex min-h-14 items-center px-5 text-[14.5px] text-g-sub transition hover:text-g-text`}
              >
                {o.h1}
              </a>
            </li>
          ))}
        </ul>
      </section>

      <CtaBand
        title={
          <>
            Try Desk free. <Muted>Set up in two minutes.</Muted>
          </>
        }
      />
    </PageShell>
  );
}
