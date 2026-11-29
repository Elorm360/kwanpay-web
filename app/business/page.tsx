import type { CSSProperties } from "react";
import {
  ArrowRight,
  BadgeCheck,
  BedDouble,
  Bus,
  Check,
  Compass,
  Laptop,
  Plus,
  QrCode,
  UserRoundCheck,
  UtensilsCrossed,
  Wallet,
} from "lucide-react";

import BusinessDemo from "@/components/business/BusinessDemo";
import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import ClosingCta from "@/components/home/ClosingCta";
import { ButtonLink } from "@/components/ui/Button";
import { Eyebrow, Heading, Lead, Section, SoonTag } from "@/components/ui/Section";
import { pageMetadata } from "@/lib/page-metadata";
import { BUSINESS_PORTAL_PATH } from "@/lib/paths";
import { CONTACT_EMAIL } from "@/lib/site";

export const metadata = pageMetadata({
  title: "For tourism businesses",
  description:
    "Get paid by travelers in seconds. Show a payment code, see it marked Paid, and keep every payment matched to its booking. No card machine needed.",
  path: "/business",
});

const kinds = [
  { icon: Compass, name: "Tours & guides", note: "Day trips, heritage tours, safaris and adventures." },
  { icon: BedDouble, name: "Hotels & guesthouses", note: "Deposits, balances and extras at checkout." },
  { icon: Bus, name: "Transport", note: "Airport pickups, shuttles, drivers and intercity rides." },
  { icon: UtensilsCrossed, name: "Food & experiences", note: "Restaurants, classes, events and attractions." },
];

const steps = [
  {
    icon: UserRoundCheck,
    title: "Sign up and get approved",
    body: "Sign in, tell us about your business, and we check it before you can take payments. That check is what makes travelers trust the name they see.",
  },
  {
    icon: QrCode,
    title: "Ask for a payment",
    body: "Enter the amount, what it's for and the booking, then show the payment code on your phone, tablet or laptop.",
  },
  {
    icon: BadgeCheck,
    title: "See it marked Paid",
    body: "The traveler scans and pays. Within seconds the request turns to Paid and lands in your payment history, matched to the booking.",
  },
];

type Item = { text: string; soon?: boolean };

const features: Item[] = [
  { text: "Payment codes for any amount, ready in seconds" },
  { text: "Paid or not, at a glance: no screenshots, no guessing" },
  { text: "Every payment matched to its booking reference" },
  { text: "A payment history you can reconcile against your bookings" },
  { text: "Works in the browser on any phone, tablet or laptop" },
  { text: "No card machine and no cash to count" },
  { text: "Payouts to Mobile Money or your bank account", soon: true },
];

const faqs = [
  {
    question: "Do I need a card machine or special hardware?",
    answer:
      "No. The business portal runs in the browser on the phone, tablet or laptop you already have. You show the payment code on screen or print it for your counter.",
  },
  {
    question: "Do travelers need the KwanPay app?",
    answer:
      "Travelers pay by scanning your code with the KwanPay app. They see your business name, what the payment is for and the exact amount before they confirm.",
  },
  {
    question: "How do I get my money out?",
    answer:
      "Payouts to Mobile Money and bank accounts are being added with a licensed partner. During the private beta we'll walk you through how you receive what you've been paid.",
  },
  {
    question: "What does it cost?",
    answer:
      "Fees are being finalised with our first businesses. We'll share them clearly before you start taking payments, with no surprises.",
  },
  {
    question: "Why do you check my business first?",
    answer:
      "So travelers can trust who they're paying. Every business is reviewed before it can take payments, and the name travelers see is the one we've checked.",
  },
];

/** Start delay for a one-off entrance animation (see globals.css). */
const delay = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

export default function BusinessPage() {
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
          <div className="mx-auto grid max-w-6xl grid-cols-1 items-center gap-16 lg:grid-cols-[1.05fr_0.95fr]">
            <div>
              <p
                className="kp-rise inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/5 px-3.5 py-1.5 text-sm font-medium text-white/85"
                style={delay(0)}
              >
                <span aria-hidden className="h-1.5 w-1.5 rounded-full bg-amber" />
                For tourism businesses
              </p>
              <h1
                className="kp-rise mt-6 text-balance text-[2.6rem] font-extrabold leading-[1.03] tracking-tight sm:text-6xl lg:text-[4rem]"
                style={delay(80)}
              >
                Get paid by travelers in seconds.
              </h1>
              <p className="kp-rise mt-6 max-w-xl text-lg leading-8 text-white/70" style={delay(160)}>
                Show a payment code, the traveler scans and pays, and you see it
                marked Paid, matched to the booking. No card machine, no cash
                chase, no &ldquo;did it go through?&rdquo;.
              </p>
              <div className="kp-rise mt-9 flex flex-wrap gap-3" style={delay(240)}>
                <ButtonLink href={BUSINESS_PORTAL_PATH} variant="accent" className="group">
                  Start accepting payments
                  <ArrowRight
                    size={16}
                    aria-hidden
                    className="transition-transform duration-200 group-hover:translate-x-0.5"
                  />
                </ButtonLink>
                <ButtonLink href="/contact?topic=business" variant="onDark">
                  Talk to us
                </ButtonLink>
              </div>
              <ul
                className="kp-rise mt-10 grid grid-cols-1 gap-3 text-sm text-white/75 sm:grid-cols-3 sm:gap-5"
                style={delay(320)}
              >
                {[
                  { icon: Laptop, text: "Works on the phone or laptop you have" },
                  { icon: BadgeCheck, text: "Paid shows only once it's really paid" },
                  { icon: Wallet, text: "Travelers pay from anywhere" },
                ].map(({ icon: Icon, text }) => (
                  <li key={text} className="flex items-start gap-2.5">
                    <Icon size={17} className="mt-0.5 shrink-0 text-amber" aria-hidden />
                    <span>{text}</span>
                  </li>
                ))}
              </ul>
            </div>
            <div className="kp-pop" style={delay(300)}>
              <BusinessDemo />
            </div>
          </div>
        </section>

        {/* Who it's for */}
        <Section tone="white">
          <Eyebrow>Who it&apos;s for</Eyebrow>
          <Heading>For every business on a traveler&apos;s trip.</Heading>
          <ul className="mt-12 grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {kinds.map(({ icon: Icon, name, note }) => (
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

        {/* How it works */}
        <Section tone="paper">
          <Eyebrow>How it works</Eyebrow>
          <Heading>From sign-up to your first payment.</Heading>
          <ol className="mt-12 grid grid-cols-1 gap-6 md:grid-cols-3">
            {steps.map(({ icon: Icon, title, body }, index) => (
              <li key={title} className="relative rounded-card border border-line bg-white p-8 shadow-card">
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
          <div className="mt-10">
            <ButtonLink href={BUSINESS_PORTAL_PATH} variant="primary">
              Sign up your business
              <ArrowRight size={16} aria-hidden />
            </ButtonLink>
          </div>
        </Section>

        {/* What you get */}
        <Section tone="white">
          <div className="grid grid-cols-1 gap-12 lg:grid-cols-[0.8fr_1.2fr]">
            <div>
              <Eyebrow>What you get</Eyebrow>
              <Heading>Know who has paid. Always.</Heading>
              <Lead>
                Everything you need to take payments from travelers, in one
                place, from the device in your pocket.
              </Lead>
            </div>
            <ul className="space-y-3.5 self-center">
              {features.map((item) => (
                <li key={item.text} className="flex gap-3 text-lg leading-8">
                  <Check size={20} className="mt-1.5 shrink-0 text-success" aria-hidden />
                  <span>
                    {item.text}
                    {item.soon && <SoonTag />}
                  </span>
                </li>
              ))}
            </ul>
          </div>
        </Section>

        {/* Questions */}
        <Section tone="paper">
          <div className="grid grid-cols-1 gap-12 lg:grid-cols-[0.8fr_1.2fr] lg:gap-16">
            <div>
              <Eyebrow>Questions</Eyebrow>
              <Heading>What businesses ask us.</Heading>
              <Lead>Something else on your mind? We&apos;re happy to walk you through it.</Lead>
              <div className="mt-8 flex flex-wrap gap-3">
                <ButtonLink href="/contact?topic=business" variant="primary">
                  Talk to us
                </ButtonLink>
                <ButtonLink href={`mailto:${CONTACT_EMAIL}`} variant="secondary" external>
                  Email us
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

        <ClosingCta />
      </main>
      <Footer />
    </>
  );
}
