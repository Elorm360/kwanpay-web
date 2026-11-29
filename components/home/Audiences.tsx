import { ArrowRight, Check } from "lucide-react";

import { ButtonLink } from "@/components/ui/Button";
import { Eyebrow, Heading, Section, SoonTag } from "@/components/ui/Section";

type Item = { text: string; soon?: boolean };

const travelers: Item[] = [
  { text: "Scan a business's QR code and pay in USDC in seconds" },
  { text: "A wallet held by DFNS: lose your phone, keep your money" },
  { text: "No crypto to buy: KwanPay pays the Stellar network fees" },
  { text: "Hold cedis, dollars and naira, and convert at a rate you see first" },
  { text: "Top up and withdraw with Mobile Money", soon: true },
];

const businesses: Item[] = [
  { text: "Register online; KwanPay opens your Stellar account for you" },
  { text: "Show a payment QR code and see it flip to Paid within seconds" },
  { text: "Accept KwanPay or any Stellar wallet, each payment matched to a booking" },
  { text: "A clean payment history for reconciliation" },
  { text: "Payouts to Mobile Money or bank", soon: true },
];

function List({ items }: { items: Item[] }) {
  return (
    <ul className="mt-6 space-y-3.5">
      {items.map((item) => (
        <li key={item.text} className="flex gap-3 leading-7">
          <Check size={18} className="mt-1 shrink-0 text-success" aria-hidden />
          <span>
            {item.text}
            {item.soon && <SoonTag />}
          </span>
        </li>
      ))}
    </ul>
  );
}

export default function Audiences() {
  return (
    <Section id="travelers" tone="white">
      <Eyebrow>Who it&apos;s for</Eyebrow>
      <Heading>Built for both sides of every trip.</Heading>

      <div className="mt-12 grid gap-6 md:grid-cols-2">
        <article className="rounded-card border border-line bg-paper p-8 transition-shadow duration-300 hover:shadow-raised">
          <h3 className="text-2xl font-bold text-ink">For travelers</h3>
          <p className="mt-2 text-charcoal/75">
            Visiting Africa or travelling within it.
          </p>
          <List items={travelers} />
          <ButtonLink href="/#how-it-works" variant="primary" className="mt-8">
            See how paying works
          </ButtonLink>
        </article>

        <article className="rounded-card border border-line bg-paper p-8 transition-shadow duration-300 hover:shadow-raised">
          <h3 className="text-2xl font-bold text-ink">For tourism businesses</h3>
          <p className="mt-2 text-charcoal/75">
            Tour operators, hotels, guesthouses, transport and restaurants.
          </p>
          <List items={businesses} />
          <ButtonLink href="/business" variant="secondary" className="mt-8">
            How it works for businesses
            <ArrowRight size={16} aria-hidden />
          </ButtonLink>
        </article>
      </div>
    </Section>
  );
}
