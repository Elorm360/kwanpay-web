import { Plus } from "lucide-react";

import JsonLd from "@/components/JsonLd";
import { ButtonLink } from "@/components/ui/Button";
import { Eyebrow, Heading, Lead, Section } from "@/components/ui/Section";
import { CONTACT_EMAIL } from "@/lib/site";

type Faq = { question: string; answer: string };

const faqs: Faq[] = [
  {
    question: "What is KwanPay?",
    answer:
      "KwanPay is a travel wallet for Africa. Travelers fund one wallet and use it to pay for transport, tours, hotels and experiences, while tourism businesses receive payments faster and with clear records.",
  },
  {
    question: "Is KwanPay available today?",
    answer:
      "KwanPay is in private beta, starting in Ghana. Businesses can sign up in the business portal today, and we're opening to travelers and more countries step by step.",
  },
  {
    question: "How do I add money to my wallet?",
    answer:
      "Mobile Money top-ups and withdrawals (MTN, Telecel and AirtelTigo) are next on our roadmap, starting in Ghana. We'll announce them here when they open.",
  },
  {
    question: "Why is KwanPay built on Stellar?",
    answer:
      "Stellar is a payment network built for fast, low-cost payments across borders in digital dollars. It lets money move between travelers and businesses in seconds, wherever they are.",
  },
  {
    question: "What happens if I lose my phone?",
    answer:
      "Your wallet isn't stored on your phone, so nothing is lost with it. Sign in to KwanPay on a new phone and you're back to the same wallet, balance and history.",
  },
  {
    question: "Do I need crypto to use KwanPay?",
    answer:
      "No. You see and pay in everyday money like dollars and cedis. KwanPay takes care of everything behind the scenes, including network fees.",
  },
  {
    question: "I run a tour, hotel or transport business. Can I accept KwanPay?",
    answer:
      "Yes. Sign up in the business portal, and once you're approved you can show a payment code and get paid by travelers straight away. Prefer a walkthrough first? Talk to us.",
  },
  {
    question: "How is my information protected?",
    answer:
      "Accounts are protected by secure sign-in, nothing that controls your money is kept on your phone, and every payment is confirmed before it shows as Paid. We only collect what we need to run the service and never sell your data; our privacy policy explains the details.",
  },
];

export default function FAQ() {
  const jsonLd = {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faqs.map((faq) => ({
      "@type": "Question",
      name: faq.question,
      acceptedAnswer: { "@type": "Answer", text: faq.answer },
    })),
  };

  return (
    <Section id="faq" tone="paper">
      <JsonLd data={jsonLd} />

      <div className="grid grid-cols-1 gap-12 lg:grid-cols-[0.8fr_1.2fr] lg:gap-16">
        <div>
          <Eyebrow>FAQ</Eyebrow>
          <Heading>Questions, answered.</Heading>
          <Lead>
            What to know about KwanPay during the private beta. Can&apos;t find
            your answer?
          </Lead>
          <div className="mt-8 flex flex-wrap gap-3">
            <ButtonLink href="/contact" variant="primary">
              Talk to the team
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
  );
}
