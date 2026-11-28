import { ArrowRight } from "lucide-react";

import { ButtonLink } from "@/components/ui/Button";
import { BUSINESS_PORTAL_PATH } from "@/lib/proof";

export default function ClosingCta() {
  return (
    <section id="get-started" className="bg-ink-deep px-6 py-20 md:py-24">
      <div className="mx-auto flex max-w-6xl flex-col items-start gap-8 md:flex-row md:items-center md:justify-between">
        <div>
          <h2 className="text-balance text-3xl font-extrabold tracking-tight text-white md:text-4xl">
            Start taking payments from travelers.
          </h2>
          <p className="mt-3 max-w-xl text-white/70">
            Register your business, get a Stellar account opened for you, and
            show your first payment QR code the same day.
          </p>
        </div>
        <div className="flex flex-wrap gap-3">
          <ButtonLink href={BUSINESS_PORTAL_PATH} variant="accent">
            Accept payments
            <ArrowRight size={16} aria-hidden />
          </ButtonLink>
          <ButtonLink href="/demo" variant="onDark">
            Talk to us
          </ButtonLink>
        </div>
      </div>
    </section>
  );
}
