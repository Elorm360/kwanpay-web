import type { CSSProperties } from "react";
import {
  ArrowRight,
  BadgeCheck,
  BedDouble,
  Car,
  Compass,
  Eye,
  Globe2,
  Plus,
  ReceiptText,
  ScanLine,
  Send,
  Smartphone,
  UtensilsCrossed,
  Wallet,
} from "lucide-react";

import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import HeroDemo from "@/components/home/HeroDemo";
import { ButtonLink } from "@/components/ui/Button";
import { Eyebrow, Heading, Lead, Section, SoonTag } from "@/components/ui/Section";
import { pageMetadata } from "@/lib/page-metadata";

export const metadata = pageMetadata({
  title: "For travelers",
  description:
    "Pay for rides, stays, tours and meals across Africa from one wallet on your phone. Scan, check the amount, tap Pay. The KwanPay app is coming soon.",
  path: "/travelers",
});

const payFor = [
  { icon: Car, name: "Rides", note: "Airport pickups, drivers, shuttles and intercity trips." },
  { icon: BedDouble, name: "Stays", note: "Hotels and guesthouses, deposits and balances." },
  { icon: Compass, name: "Tours", note: "Guides, safaris, heritage tours and day trips." },
  { icon: UtensilsCrossed, name: "Food & fun", note: "Restaurants, classes, events and attractions." },
];

const steps = [
  { icon: ScanLine, title: "Scan the code", body: "The business shows a payment code on their phone or at the counter." },
  { icon: Eye, title: "Check the details", body: "See who you're paying, what it's for and exactly how much." },
  { icon: BadgeCheck, title: "Tap Pay", body: "It goes through in seconds. You get a receipt, and they see it straight away." },
];

const features = [
  {
    icon: Smartphone,
    title: "Lose your phone, not your money",
    body: "Your wallet isn't stored on your phone. Sign in on a new one and your balance and history are right there.",
  },
  {
    icon: Wallet,
    title: "Cedis, dollars and naira",
    body: "Hold the currencies you need for your trip, and convert at a rate you see before you confirm.",
  },
  {
    icon: Send,
    title: "Send money to friends",
    body: "Split a dinner or pay back a friend who's also on KwanPay, in seconds.",
  },
  {
    icon: ReceiptText,
    title: "A record of every payment",
    body: "Every payment is saved in your activity, so you always know what you spent and where.",
  },
];

const faqs = [
  {
    question: "When can I download KwanPay?",
    answer:
      "KwanPay is in private beta in Ghana while we get every detail right. The app is coming to the Play Store and App Store, starting in Ghana. Follow our roadmap to see where we are.",
  },
  {
    question: "Which countries does KwanPay work in?",
    answer:
      "We're starting in Ghana, with the places travelers already go and the businesses that host them. More African countries will follow, one at a time.",
  },
  {
    question: "How do I add money to my wallet?",
    answer:
      "Top-ups and withdrawals with Mobile Money (MTN MoMo, Telecel Cash and AirtelTigo Money) are what we're building next, with a licensed partner.",
  },
  {
    question: "Is it safe?",
    answer:
      "You always see who you're paying and the exact amount before you confirm, every business is checked before it can take payments, and nothing that controls your money is kept on your phone.",
  },
];

/** Start delay for a one-off entrance animation (see globals.css). */
const delay = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

export default function TravelersPage() {
  return (
    <>
      <Navbar />
      <main id="main">
        {/* Hero */}
        <section className="relative isolate overflow-hidden bg-ink-deep px-6 pb-20 pt-32 text-white md:pb-28 md:pt-40">
          <div
            aria-hidden
            className="absolute inset-0 -z-10 bg-[linear-gradient(to_right,rgb(255_255_255/0.05)_1px,transparent_1px),linear-gradient(to_bottom,rgb(255_255_255/0.05)_1px,transparent_1px)] bg-[size:56px_56px] [mask-image:linear-gradient(to_bottom,black_40%,transparent)]"
          />
          <div className="mx-auto grid max-w-6xl grid-cols-1 items-center gap-16 lg:grid-cols-[1.1fr_0.9fr]">
            <div>
              <p
                className="kp-rise inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/5 px-3.5 py-1.5 text-sm font-medium text-white/85"
                style={delay(0)}
              >
                <span aria-hidden className="h-1.5 w-1.5 rounded-full bg-amber" />
                For travelers
              </p>
              <h1
                className="kp-rise mt-6 text-balance text-[2.6rem] font-extrabold leading-[1.03] tracking-tight sm:text-6xl lg:text-[4rem]"
                style={delay(80)}
              >
                Your whole trip, paid from your phone.
              </h1>
              <p className="kp-rise mt-6 max-w-xl text-lg leading-8 text-white/70" style={delay(160)}>
                No cash to carry, no exchange counters, no card that might be
                declined. Scan, check the amount, tap Pay, and get on with
                your trip.
              </p>
              <div className="kp-rise mt-9 flex flex-wrap gap-3" style={delay(240)}>
                <ButtonLink href="#app" variant="accent" className="group">
                  Get the app
                  <ArrowRight
                    size={16}
                    aria-hidden
                    className="transition-transform duration-200 group-hover:translate-x-0.5"
                  />
                </ButtonLink>
                <ButtonLink href="#how" variant="onDark">
                  How paying works
                </ButtonLink>
              </div>
            </div>
            <div className="kp-pop" style={delay(300)}>
              <HeroDemo />
            </div>
          </div>
        </section>

        {/* What you can pay for */}
        <Section tone="white">
          <Eyebrow>Pay for anything on your trip</Eyebrow>
          <Heading>From the airport to the last night out.</Heading>
          <ul className="mt-12 grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {payFor.map(({ icon: Icon, name, note }) => (
              <li
                key={name}
                className="rounded-card border border-line bg-paper p-6 transition duration-300 hover:-translate-y-0.5 hover:shadow-card"
              >
                <span className="flex h-11 w-11 items-center justify-center rounded-control bg-ink text-amber">
                  <Icon size={20} aria-hidden />
                </span>
                <h3 className="mt-5 text-lg font-bold text-ink">{name}</h3>
                <p className="mt-1.5 text-charcoal/75">{note}</p>
              </li>
            ))}
          </ul>
        </Section>

        {/* How paying works */}
        <Section id="how" tone="paper">
          <Eyebrow>How paying works</Eyebrow>
          <Heading>Three taps, every time.</Heading>
          <ol className="mt-12 grid grid-cols-1 gap-6 md:grid-cols-3">
            {steps.map(({ icon: Icon, title, body }, index) => (
              <li key={title} className="rounded-card border border-line bg-white p-8 shadow-card">
                <div className="flex items-center justify-between">
                  <span className="flex h-11 w-11 items-center justify-center rounded-control bg-ink text-amber">
                    <Icon size={20} aria-hidden />
                  </span>
                  <span className="font-mono text-sm font-semibold text-muted">0{index + 1}</span>
                </div>
                <h3 className="mt-6 text-xl font-bold text-ink">{title}</h3>
                <p className="mt-3 leading-7 text-charcoal/75">{body}</p>
              </li>
            ))}
          </ol>
        </Section>

        {/* Why KwanPay */}
        <Section tone="white">
          <div className="grid grid-cols-1 gap-12 lg:grid-cols-[0.8fr_1.2fr]">
            <div>
              <Eyebrow>Why travelers like it</Eyebrow>
              <Heading>Made for being on the move.</Heading>
              <Lead>
                One wallet for the whole trip, built for real conditions: busy
                streets, patchy signal and a phone that might get lost.
              </Lead>
            </div>
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              {features.map(({ icon: Icon, title, body }) => (
                <article
                  key={title}
                  className="rounded-card bg-paper p-6 transition duration-300 hover:-translate-y-0.5 hover:shadow-card"
                >
                  <span className="flex h-10 w-10 items-center justify-center rounded-control bg-amber-tint text-amber-ink">
                    <Icon size={20} aria-hidden />
                  </span>
                  <h3 className="mt-5 text-lg font-bold text-ink">{title}</h3>
                  <p className="mt-2 leading-7 text-charcoal/75">{body}</p>
                </article>
              ))}
            </div>
          </div>
        </Section>

        {/* Get the app */}
        <section id="app" className="bg-ink-deep px-6 py-20 text-white md:py-28">
          <div className="kp-reveal mx-auto grid grid-cols-1 max-w-6xl items-center gap-12 lg:grid-cols-[1.1fr_0.9fr]">
            <div>
              <p className="inline-flex items-center gap-2 text-sm font-semibold text-white/70">
                <span aria-hidden className="h-1.5 w-1.5 rounded-full bg-amber" />
                Get the app
              </p>
              <h2 className="mt-4 text-balance text-3xl font-extrabold tracking-tight md:text-5xl">
                KwanPay is coming to your phone.
              </h2>
              <p className="mt-5 max-w-xl text-lg leading-8 text-white/70">
                We&apos;re in private beta in Ghana, getting every detail right
                before we open to everyone. The app is coming to Android and
                iPhone, starting in Ghana.
              </p>
              <ul className="mt-8 flex flex-wrap gap-3">
                <StoreBadge store="Google Play" device="Android" />
                <StoreBadge store="App Store" device="iPhone" />
              </ul>
              <div className="mt-8">
                <ButtonLink href="/early-access" variant="accent">
                  Join early access <ArrowRight size={16} aria-hidden />
                </ButtonLink>
              </div>
              <a
                href="/roadmap"
                className="mt-8 inline-flex items-center gap-1.5 font-semibold text-amber hover:text-white"
              >
                See where we are on the roadmap <ArrowRight size={16} aria-hidden />
              </a>
            </div>
            <ul className="grid gap-3 text-white/80">
              {[
                { icon: Globe2, text: "Starting in Ghana, then more African countries" },
                { icon: Wallet, text: "Mobile Money top-ups and withdrawals" },
                { icon: Smartphone, text: "Android and iPhone" },
              ].map(({ icon: Icon, text }, index) => (
                <li key={text} className="flex items-center gap-3 rounded-card border border-white/10 bg-white/5 p-4">
                  <Icon size={18} className="shrink-0 text-amber" aria-hidden />
                  <span>
                    {text}
                    {index === 1 ? <SoonTag /> : null}
                  </span>
                </li>
              ))}
            </ul>
          </div>
        </section>

        {/* Questions */}
        <Section tone="paper">
          <div className="grid grid-cols-1 gap-12 lg:grid-cols-[0.8fr_1.2fr] lg:gap-16">
            <div>
              <Eyebrow>Questions</Eyebrow>
              <Heading>What travelers ask us.</Heading>
              <Lead>Can&apos;t find your answer? We&apos;re happy to help.</Lead>
              <div className="mt-8">
                <ButtonLink href="/contact?topic=traveler" variant="primary">
                  Contact us
                </ButtonLink>
              </div>
            </div>
            <div className="space-y-3">
              {faqs.map((faq, index) => (
                <details
                  key={faq.question}
                  open={index === 0}
                  className="group rounded-card border border-line bg-white px-6 py-5 open:shadow-card"
                >
                  <summary className="flex cursor-pointer list-none items-center justify-between gap-6 [&::-webkit-details-marker]:hidden">
                    <h3 className="text-lg font-bold leading-7 text-ink">{faq.question}</h3>
                    <span
                      aria-hidden
                      className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-amber-tint text-amber-ink transition-transform duration-300 group-open:rotate-45"
                    >
                      <Plus size={16} />
                    </span>
                  </summary>
                  <p className="mt-3 pr-10 leading-7 text-charcoal/75">{faq.answer}</p>
                </details>
              ))}
            </div>
          </div>
        </Section>
      </main>
      <Footer />
    </>
  );
}

/** A store button that isn't live yet. Text only: no store logos. */
function StoreBadge({ store, device }: { store: string; device: string }) {
  return (
    <li
      aria-label={`${store} for ${device}: coming soon`}
      className="flex min-w-[190px] items-center gap-3 rounded-control border border-white/20 bg-black/40 px-4 py-3"
    >
      <Smartphone size={22} className="shrink-0 text-white/80" aria-hidden />
      <span>
        <span className="block text-[11px] font-semibold uppercase tracking-wide text-amber">Coming soon</span>
        <span className="block font-bold leading-tight">{store}</span>
      </span>
    </li>
  );
}
