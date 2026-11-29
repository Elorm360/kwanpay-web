import { BookCheck, KeyRound, SearchCheck, ShieldCheck } from "lucide-react";

import { Eyebrow, Heading, Lead, Section } from "@/components/ui/Section";

const facts = [
  {
    icon: KeyRound,
    title: "No keys on your phone",
    body: "Wallet keys are held by DFNS, a wallet infrastructure provider, not stored on the device. Lose or reset your phone, sign in again, and your wallet is still there.",
  },
  {
    icon: SearchCheck,
    title: "Checked on Stellar before it counts",
    body: "A payment is marked paid only after KwanPay finds it on the Stellar network with the right amount, asset, recipient and reference. Anyone can look it up.",
  },
  {
    icon: BookCheck,
    title: "A ledger that always balances",
    body: "Every movement is recorded as matching entries that must net to zero, through audited server functions. The app can't change a balance, and records can't be rewritten.",
  },
  {
    icon: ShieldCheck,
    title: "Your data, kept minimal",
    body: "We collect what we need to run your wallet, never sell it, and don't use advertising trackers.",
  },
];

export default function TrustFacts() {
  return (
    <Section id="trust" tone="paper">
      <div className="grid gap-12 lg:grid-cols-[0.8fr_1.2fr]">
        <div>
          <Eyebrow>Security</Eyebrow>
          <Heading>Built so the money always adds up.</Heading>
          <Lead>
            Trust in a wallet comes from how it&apos;s built, not from badges.
            Here is what happens behind every payment.
          </Lead>
        </div>

        <div className="grid gap-4 sm:grid-cols-2">
          {facts.map(({ icon: Icon, title, body }) => (
            <article
              key={title}
              className="rounded-card bg-white p-6 shadow-card transition duration-300 hover:-translate-y-0.5 hover:shadow-raised"
            >
              <span className="flex h-10 w-10 items-center justify-center rounded-control bg-amber-tint text-amber-deep">
                <Icon size={20} aria-hidden />
              </span>
              <h3 className="mt-5 text-lg font-bold text-ink">{title}</h3>
              <p className="mt-2 leading-7 text-charcoal/75">{body}</p>
            </article>
          ))}
        </div>
      </div>
    </Section>
  );
}
