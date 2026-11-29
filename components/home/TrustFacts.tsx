import { BadgeCheck, Eye, ShieldCheck, Smartphone } from "lucide-react";

import { Eyebrow, Heading, Lead, Section } from "@/components/ui/Section";

const facts = [
  {
    icon: Smartphone,
    title: "Lose your phone, not your money",
    body: "Your wallet isn't stored on your phone. Get a new one, sign in, and your balance and history are right where you left them.",
  },
  {
    icon: BadgeCheck,
    title: "Every payment confirmed before it counts",
    body: "A payment shows as Paid only once it has actually gone through, for the right amount, to the right business. No guessing, no screenshots as proof.",
  },
  {
    icon: Eye,
    title: "You see the exact amount first",
    body: "Every payment shows who is asking, what it's for and how much before you confirm. Nothing leaves your wallet until you tap Pay.",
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
      <div className="grid grid-cols-1 gap-12 lg:grid-cols-[0.8fr_1.2fr]">
        <div>
          <Eyebrow>Security</Eyebrow>
          <Heading>Your money, kept safe.</Heading>
          <Lead>
            Trust in a wallet comes from how it&apos;s built, not from badges.
            Here is what happens behind every payment.
          </Lead>
        </div>

        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
          {facts.map(({ icon: Icon, title, body }) => (
            <article
              key={title}
              className="rounded-card bg-white p-6 shadow-card transition duration-300 hover:-translate-y-0.5 hover:shadow-raised"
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
  );
}
