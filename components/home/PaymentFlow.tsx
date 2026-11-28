import { CheckCircle2, QrCode, ScanLine } from "lucide-react";

import { Eyebrow, Heading, Lead, Section } from "@/components/ui/Section";

const steps = [
  {
    icon: QrCode,
    title: "The business shows a QR code",
    body: "In the KwanPay business portal, the operator enters the amount and booking and shows a payment QR code. It's a standard Stellar payment request.",
  },
  {
    icon: ScanLine,
    title: "The traveler scans and pays",
    body: "The traveler sees who is asking and how much, then pays in USDC from a KwanPay wallet held by DFNS. KwanPay covers the network fee.",
  },
  {
    icon: CheckCircle2,
    title: "Verified on Stellar, then marked paid",
    body: "KwanPay checks the payment on the Stellar network (amount, asset, recipient and reference) before both sides see Paid, usually within seconds.",
  },
];

export default function PaymentFlow() {
  return (
    <Section id="how-it-works" tone="paper">
      <Eyebrow>How it works</Eyebrow>
      <Heading>How a payment moves.</Heading>
      <Lead>
        No cash hand-offs, no card that might be declined, no &ldquo;did it go
        through?&rdquo;. Three steps, and both sides see the same record.
      </Lead>

      <ol className="mt-14 grid gap-6 md:grid-cols-3">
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
  );
}
