import type { CSSProperties } from "react";
import Link from "next/link";
import { ArrowRight, Banknote, ScanLine, ShieldCheck } from "lucide-react";

import HeroDemo from "@/components/home/HeroDemo";
import { ButtonLink } from "@/components/ui/Button";
import { BUSINESS_PORTAL_PATH } from "@/lib/paths";

const promises = [
  { icon: ScanLine, text: "Scan and pay in seconds" },
  { icon: ShieldCheck, text: "Lose your phone, keep your money" },
  { icon: Banknote, text: "No cash, no exchange counters" },
];

/** Start delay for a one-off entrance animation (see globals.css). */
const delay = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

/**
 * Dark hero: the promise in plain words, the actions, and a phone the
 * visitor can use to make an example payment.
 */
export default function HomeHero() {
  return (
    <section className="relative isolate overflow-hidden bg-ink-deep px-6 pb-20 pt-32 text-white md:pb-28 md:pt-40">
      {/* A soft grid that fades toward the bottom. */}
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
            Private beta · Starting in Ghana
          </p>

          <h1
            className="kp-rise mt-6 text-balance text-[2.75rem] font-extrabold leading-[1.02] tracking-tight sm:text-6xl lg:text-[4.25rem]"
            style={delay(80)}
          >
            Pay for your whole trip across Africa, in seconds.
          </h1>

          <p className="kp-rise mt-6 max-w-xl text-lg leading-8 text-white/70" style={delay(160)}>
            Rides, stays, tours and meals, paid from one wallet on your phone.
            Scan, check the amount, tap Pay. The business sees it straight away.
          </p>

          <div className="kp-rise mt-9 flex flex-wrap gap-3" style={delay(240)}>
            <ButtonLink href="/travelers#app" variant="accent" className="group">
              Get the app
              <ArrowRight
                size={16}
                aria-hidden
                className="transition-transform duration-200 group-hover:translate-x-0.5"
              />
            </ButtonLink>
            <ButtonLink href="/#how-it-works" variant="onDark">
              See how it works
            </ButtonLink>
          </div>
          <p className="kp-rise mt-5 text-sm text-white/65" style={delay(280)}>
            Run a tourism business?{" "}
            <Link
              href={BUSINESS_PORTAL_PATH}
              className="inline-flex items-center gap-1 py-2.5 font-semibold text-white underline decoration-white/30 underline-offset-4 hover:decoration-amber"
            >
              Accept payments <ArrowRight size={14} aria-hidden />
            </Link>
          </p>

          <ul
            className="kp-rise mt-10 grid grid-cols-1 gap-3 text-sm text-white/75 sm:grid-cols-3 sm:gap-5"
            style={delay(320)}
          >
            {promises.map(({ icon: Icon, text }) => (
              <li key={text} className="flex items-start gap-2.5">
                <Icon size={17} className="mt-0.5 shrink-0 text-amber" aria-hidden />
                <span>{text}</span>
              </li>
            ))}
          </ul>
        </div>

        <div className="kp-pop" style={delay(300)}>
          <HeroDemo />
        </div>
      </div>
    </section>
  );
}
