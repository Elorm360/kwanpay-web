import type { CSSProperties } from "react";
import QRCode from "qrcode";
import { ArrowRight, ArrowUpRight, Check, KeyRound, Timer, Wallet } from "lucide-react";

import { ButtonLink } from "@/components/ui/Button";
import { BUSINESS_PORTAL_PATH, FIRST_MERCHANT_PAYMENT as PAID } from "@/lib/proof";

const facts = [
  { icon: Timer, text: "Settles on Stellar in seconds" },
  { icon: KeyRound, text: "Keys held by DFNS, never on the phone" },
  { icon: Wallet, text: "No crypto to buy: KwanPay pays network fees" },
];

/** Start delay for a one-off entrance animation (see globals.css). */
const delay = (ms: number, extra: Record<string, string> = {}) =>
  ({ "--d": `${ms}ms`, ...extra }) as CSSProperties;

/**
 * Dark hero: what KwanPay does, the one action, and the real product: a
 * business's payment request and the traveler's confirmation, taken from the
 * first payment made on Stellar Testnet. On load it plays the payment once:
 * the request appears, is scanned, flips to Paid, and the confirmation lands.
 */
export default async function HomeHero() {
  const qr = await QRCode.toString(PAID.sep7Uri, {
    type: "svg",
    margin: 0,
    errorCorrectionLevel: "M",
    color: { dark: "#13162b", light: "#ffffff" },
  });

  return (
    <section className="relative isolate overflow-hidden bg-ink-deep px-6 pb-20 pt-32 text-white md:pb-28 md:pt-40">
      {/* A fine grid: structure, not decoration. Fades out toward the bottom. */}
      <div
        aria-hidden
        className="absolute inset-0 -z-10 bg-[linear-gradient(to_right,rgb(255_255_255/0.05)_1px,transparent_1px),linear-gradient(to_bottom,rgb(255_255_255/0.05)_1px,transparent_1px)] bg-[size:56px_56px] [mask-image:linear-gradient(to_bottom,black_40%,transparent)]"
      />

      <div className="mx-auto grid max-w-6xl items-center gap-16 lg:grid-cols-[1.1fr_0.9fr]">
        <div>
          <p
            className="kp-rise inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/5 px-3.5 py-1.5 text-sm font-medium text-white/85"
            style={delay(0)}
          >
            <span aria-hidden className="h-1.5 w-1.5 rounded-full bg-success" />
            Live on Stellar Testnet · Private beta
          </p>

          <h1
            className="kp-rise mt-6 text-balance text-[2.75rem] font-extrabold leading-[1.02] tracking-tight sm:text-6xl lg:text-[4.5rem]"
            style={delay(80)}
          >
            Cross-border payments for African travel.
          </h1>

          <p className="kp-rise mt-6 max-w-xl text-lg leading-8 text-white/70" style={delay(160)}>
            Travelers pay tours, hotels and drivers in digital dollars from a
            wallet they can&apos;t lose. Businesses get paid on Stellar in
            seconds, matched to the booking.
          </p>

          <div className="kp-rise mt-9 flex flex-wrap gap-3" style={delay(240)}>
            <ButtonLink href={BUSINESS_PORTAL_PATH} variant="accent" className="group">
              Accept payments
              <ArrowRight size={16} aria-hidden className="transition-transform duration-200 group-hover:translate-x-0.5" />
            </ButtonLink>
            <ButtonLink href="/#how-it-works" variant="onDark">
              See how it works
            </ButtonLink>
          </div>

          <ul
            className="kp-rise mt-10 grid gap-3 text-sm text-white/70 sm:grid-cols-3 sm:gap-5"
            style={delay(320)}
          >
            {facts.map(({ icon: Icon, text }) => (
              <li key={text} className="flex items-start gap-2.5">
                <Icon size={17} className="mt-0.5 shrink-0 text-amber" aria-hidden />
                <span>{text}</span>
              </li>
            ))}
          </ul>
        </div>

        {/* The product, as it happened: the request and the confirmation. */}
        <figure className="relative mx-auto w-full max-w-[400px] pb-[8.5rem] sm:pb-[6.5rem]">
          <div className="kp-pop rounded-sheet bg-white p-7 text-ink shadow-raised" style={delay(300)}>
            <div className="flex items-center justify-between">
              <div>
                <p className="text-sm font-semibold">{PAID.business}</p>
                <p className="text-xs text-muted">{PAID.city} · Payment request</p>
              </div>
              {/* Waiting, then Paid once the scan has gone through. */}
              <span className="inline-grid text-xs font-bold">
                <span
                  aria-hidden
                  className="kp-fade-out col-start-1 row-start-1 rounded-full bg-amber-tint px-2.5 py-1 text-amber-deep"
                  style={delay(1750)}
                >
                  Waiting
                </span>
                <span
                  className="kp-fade-in col-start-1 row-start-1 rounded-full bg-success/10 px-2.5 py-1 text-center text-success"
                  style={delay(1900)}
                >
                  Paid
                </span>
              </span>
            </div>
            <p className="mt-5 text-4xl font-extrabold tabular-nums tracking-tight">
              {PAID.asset} {PAID.amount}
            </p>
            <div className="relative mx-auto mt-6 w-44">
              <div
                aria-hidden
                className="[&_svg]:h-auto [&_svg]:w-full"
                dangerouslySetInnerHTML={{ __html: qr }}
              />
              <span
                aria-hidden
                className="kp-scan pointer-events-none absolute inset-x-[-8px] top-0 h-0.5 rounded-full bg-amber shadow-[0_0_12px_2px_rgb(217_142_59/0.55)]"
                style={delay(800, { "--scan-distance": "176px" })}
              />
            </div>
            <p className="mt-5 text-center text-xs text-muted">
              Scan with KwanPay or any Stellar wallet
            </p>
          </div>

          <div
            className="kp-pop absolute -left-3 bottom-0 w-[88%] rounded-card border border-white/10 bg-ink-soft p-5 shadow-raised sm:-left-10"
            style={delay(2100)}
          >
            <div className="flex items-start gap-3">
              <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-success">
                <Check size={18} aria-hidden />
              </span>
              <div className="min-w-0">
                <p className="font-semibold">
                  {PAID.asset} {PAID.amount} paid to {PAID.business}
                </p>
                <p className="mt-0.5 text-sm text-white/60">
                  Settled on Stellar · ledger {PAID.ledger.toLocaleString("en-US")}
                </p>
                <a
                  href={PAID.explorerUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="mt-2 inline-flex items-center gap-1 font-mono text-xs text-amber hover:underline"
                >
                  {PAID.txHash.slice(0, 8)}…{PAID.txHash.slice(-4)}
                  <ArrowUpRight size={13} aria-hidden />
                </a>
              </div>
            </div>
          </div>

          <figcaption className="sr-only">
            A KwanPay payment request for {PAID.asset} {PAID.amount} from {PAID.business},
            shown as a QR code, and the traveler&apos;s confirmation that it settled on
            Stellar. This was the first merchant payment on Stellar Testnet, on {PAID.date}.
          </figcaption>
        </figure>
      </div>
    </section>
  );
}
