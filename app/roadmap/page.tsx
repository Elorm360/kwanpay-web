import type { CSSProperties } from "react";
import { ArrowRight, Check, CircleDot, Flag, Hammer, Sparkles, type LucideIcon } from "lucide-react";

import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import ClosingCta from "@/components/home/ClosingCta";
import { ButtonLink } from "@/components/ui/Button";
import { Section } from "@/components/ui/Section";

type Stage = {
  key: string;
  label: string;
  title: string;
  summary: string;
  icon: LucideIcon;
  state: "live" | "building" | "planned";
  forTravelers: string[];
  forBusinesses: string[];
};

// What users get at each stage, in plain words. Keep in step with
// docs/ROADMAP.md (the engineering plan), which holds the technical detail.
const stages: Stage[] = [
  {
    key: "live",
    label: "Live now",
    title: "Early access",
    summary: "Running today with test money, so we can get every detail right before real money moves.",
    icon: Check,
    state: "live",
    forTravelers: [
      "The KwanPay app, with a wallet that isn't lost with your phone",
      "Pay a business by scanning its code, and see the exact amount first",
      "Hold cedis, dollars and naira, and convert between them",
      "Send money to other KwanPay users",
      "ID verification, with spending limits for each level",
    ],
    forBusinesses: [
      "Sign up in the business portal and get approved",
      "Ask for a payment with a code and see it marked Paid in seconds",
      "Every payment matched to its booking, with a payment history",
      "Monthly statements you can print or open in a spreadsheet",
    ],
  },
  {
    key: "next",
    label: "Building next",
    title: "Money in and out",
    summary: "Connecting KwanPay to the ways people already move money, with a licensed partner.",
    icon: Hammer,
    state: "building",
    forTravelers: [
      "Top up and withdraw with MTN MoMo, Telecel Cash and AirtelTigo Money",
      "Receipts you can share, and payment notifications",
      "Phone number verification",
    ],
    forBusinesses: [
      "Payouts to Mobile Money or your bank account",
      "See payments arrive even when the portal isn't open",
    ],
  },
  {
    key: "launch",
    label: "Launch",
    title: "Public launch in Ghana",
    summary: "Opening KwanPay to everyone, after an independent security review and the right approvals.",
    icon: Flag,
    state: "planned",
    forTravelers: ["KwanPay on the Play Store and App Store", "Real money, for everyone in Ghana"],
    forBusinesses: ["Open sign-up for tourism businesses across Ghana", "Take real payments from travelers"],
  },
  {
    key: "later",
    label: "Later",
    title: "Across Africa",
    summary: "Growing one country at a time, on what we built in Ghana.",
    icon: Sparkles,
    state: "planned",
    forTravelers: ["More African countries and currencies", "Trip budgeting and spending insights"],
    forBusinesses: ["Businesses in more countries", "Tools that grow with your business"],
  },
];

const STATE_STYLE = {
  live: { chip: "bg-success/10 text-success", dot: "bg-success text-white", ring: "border-success/30" },
  building: { chip: "bg-amber-tint text-amber-ink", dot: "bg-amber text-ink", ring: "border-amber/40" },
  planned: { chip: "bg-ink/5 text-muted", dot: "bg-white text-muted ring-1 ring-line", ring: "border-line" },
} as const;

/** Start delay for a one-off entrance animation (see globals.css). */
const delay = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

export default function RoadmapPage() {
  return (
    <>
      <Navbar />
      <main id="main">
        {/* Hero */}
        <section className="relative isolate overflow-hidden bg-ink-deep px-6 pb-16 pt-32 text-white md:pb-20 md:pt-40">
          <div
            aria-hidden
            className="absolute inset-0 -z-10 bg-[linear-gradient(to_right,rgb(255_255_255/0.05)_1px,transparent_1px),linear-gradient(to_bottom,rgb(255_255_255/0.05)_1px,transparent_1px)] bg-[size:56px_56px] [mask-image:linear-gradient(to_bottom,black_40%,transparent)]"
          />
          <div className="mx-auto max-w-6xl">
            <p
              className="kp-rise inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/5 px-3.5 py-1.5 text-sm font-medium text-white/85"
              style={delay(0)}
            >
              <span aria-hidden className="h-1.5 w-1.5 rounded-full bg-amber" />
              Roadmap · Updated November 2026
            </p>
            <h1
              className="kp-rise mt-6 max-w-3xl text-balance text-[2.6rem] font-extrabold leading-[1.03] tracking-tight sm:text-6xl"
              style={delay(80)}
            >
              Where KwanPay is going.
            </h1>
            <p className="kp-rise mt-6 max-w-2xl text-lg leading-8 text-white/70" style={delay(160)}>
              What you can use today, what we&apos;re building next, and what
              comes after. Some steps depend on partners and regulators, so we
              share the order, not dates.
            </p>

            {/* The four stages at a glance */}
            <ol className="kp-rise mt-12 grid grid-cols-2 gap-3 md:grid-cols-4" style={delay(240)}>
              {stages.map((stage) => {
                const Icon = stage.icon;
                const current = stage.state === "building";
                return (
                  <li key={stage.key}>
                    <a
                      href={`#${stage.key}`}
                      className={`flex h-full flex-col rounded-card border p-4 transition-colors hover:bg-white/10 ${
                        current ? "border-amber/60 bg-white/10" : "border-white/10 bg-white/5"
                      }`}
                    >
                      <span className="flex items-center gap-2 text-sm font-semibold text-white/60">
                        <Icon size={15} className={stage.state === "live" ? "text-[#5fd39a]" : "text-amber"} aria-hidden />
                        {stage.label}
                      </span>
                      <span className="mt-1.5 font-bold">{stage.title}</span>
                      {current ? <span className="mt-1 text-xs font-semibold text-amber">We are here</span> : null}
                    </a>
                  </li>
                );
              })}
            </ol>
          </div>
        </section>

        {/* Stages in detail */}
        <Section tone="paper">
          <ol className="relative space-y-6">
            <span aria-hidden className="absolute bottom-6 left-[19px] top-6 hidden w-0.5 bg-line md:block" />
            {stages.map((stage) => {
              const Icon = stage.icon;
              const style = STATE_STYLE[stage.state];
              const mark = stage.state === "live";
              return (
                <li key={stage.key} id={stage.key} className="relative md:pl-16">
                  <span
                    aria-hidden
                    className={`absolute left-0 top-8 hidden h-10 w-10 items-center justify-center rounded-full md:flex ${style.dot}`}
                  >
                    <Icon size={18} />
                  </span>
                  <article className={`rounded-sheet border bg-white p-6 shadow-card md:p-8 ${style.ring}`}>
                    <div className="flex flex-wrap items-center gap-3">
                      <span className={`rounded-full px-3 py-1 text-xs font-bold ${style.chip}`}>{stage.label}</span>
                      {stage.state === "building" ? (
                        <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-amber-ink">
                          <CircleDot size={13} aria-hidden /> We are here
                        </span>
                      ) : null}
                    </div>
                    <h2 className="mt-4 text-2xl font-extrabold tracking-tight text-ink md:text-3xl">{stage.title}</h2>
                    <p className="mt-2 max-w-2xl leading-7 text-charcoal/75">{stage.summary}</p>

                    <div className="mt-6 grid grid-cols-1 gap-6 md:grid-cols-2">
                      <ItemList title="For travelers" items={stage.forTravelers} done={mark} />
                      <ItemList title="For businesses" items={stage.forBusinesses} done={mark} />
                    </div>
                  </article>
                </li>
              );
            })}
          </ol>
        </Section>

        {/* Shape what comes next */}
        <Section tone="white">
          <div className="flex flex-col items-start gap-6 rounded-sheet bg-paper p-8 md:flex-row md:items-center md:justify-between md:p-10">
            <div>
              <h2 className="text-2xl font-extrabold tracking-tight text-ink md:text-3xl">Help shape what comes next.</h2>
              <p className="mt-2 max-w-xl leading-7 text-charcoal/75">
                Run a tourism business, or travel across Africa often? Tell us
                what would make paying easier. It changes what we build first.
              </p>
            </div>
            <ButtonLink href="/contact" variant="primary">
              Share an idea
              <ArrowRight size={16} aria-hidden />
            </ButtonLink>
          </div>
        </Section>

        <ClosingCta />
      </main>
      <Footer />
    </>
  );
}

function ItemList({ title, items, done }: { title: string; items: string[]; done: boolean }) {
  return (
    <div>
      <p className="text-sm font-bold text-ink">{title}</p>
      <ul className="mt-3 space-y-2.5">
        {items.map((item) => (
          <li key={item} className="flex gap-2.5 leading-7 text-charcoal">
            {done ? (
              <Check size={16} className="mt-1.5 shrink-0 text-success" aria-hidden />
            ) : (
              <span aria-hidden className="mt-3 h-1.5 w-1.5 shrink-0 rounded-full bg-muted/60" />
            )}
            {item}
          </li>
        ))}
      </ul>
    </div>
  );
}
