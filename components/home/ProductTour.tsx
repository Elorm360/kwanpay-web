"use client";

import { useEffect, useRef, useState, type CSSProperties } from "react";
import { ArrowUpRight, CheckCircle2, Loader2, QrCode, ScanLine, ShieldCheck } from "lucide-react";

import { FIRST_MERCHANT_PAYMENT as PAID } from "@/lib/proof";

const STEP_MS = 6000;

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

/**
 * A three-step tour of a real payment. It advances on its own (with a
 * progress bar) until the visitor picks a step, pauses while hovered or
 * focused, and never auto-plays for people who prefer reduced motion. All
 * steps are in the page, so it reads fine without JavaScript.
 */
export default function ProductTour({ qrSvg }: { qrSvg: string }) {
  const [active, setActive] = useState(0);
  const [paused, setPaused] = useState(false);
  const [chosen, setChosen] = useState(false);
  const [autoplay, setAutoplay] = useState(false);
  const tabs = useRef<(HTMLButtonElement | null)[]>([]);

  // Auto-play only for visitors who haven't asked for reduced motion.
  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    const update = () => setAutoplay(!query.matches);
    update();
    query.addEventListener("change", update);
    return () => query.removeEventListener("change", update);
  }, []);

  const running = autoplay && !paused && !chosen;

  useEffect(() => {
    if (!running) return;
    const timer = setTimeout(() => setActive((i) => (i + 1) % steps.length), STEP_MS);
    return () => clearTimeout(timer);
  }, [running, active]);

  function choose(index: number) {
    setChosen(true);
    setActive(index);
  }

  function onKeyDown(event: React.KeyboardEvent, index: number) {
    const next =
      event.key === "ArrowDown" || event.key === "ArrowRight"
        ? (index + 1) % steps.length
        : event.key === "ArrowUp" || event.key === "ArrowLeft"
          ? (index - 1 + steps.length) % steps.length
          : null;
    if (next === null) return;
    event.preventDefault();
    choose(next);
    tabs.current[next]?.focus();
  }

  return (
    <div
      className="mt-14 grid items-center gap-10 lg:grid-cols-[0.95fr_1.05fr] lg:gap-16"
      onMouseEnter={() => setPaused(true)}
      onMouseLeave={() => setPaused(false)}
      onFocusCapture={() => setPaused(true)}
      onBlurCapture={() => setPaused(false)}
    >
      <div role="tablist" aria-label="How a payment moves" aria-orientation="vertical" className="space-y-3">
        {steps.map(({ icon: Icon, title, body }, index) => {
          const selected = index === active;
          return (
            <button
              key={title}
              ref={(el) => {
                tabs.current[index] = el;
              }}
              role="tab"
              id={`tour-tab-${index}`}
              aria-selected={selected}
              aria-controls={`tour-panel-${index}`}
              tabIndex={selected ? 0 : -1}
              onClick={() => choose(index)}
              onKeyDown={(e) => onKeyDown(e, index)}
              className={`relative w-full overflow-hidden rounded-card border p-6 text-left transition-all duration-300 ${
                selected
                  ? "border-ink/10 bg-white shadow-raised"
                  : "border-transparent bg-transparent hover:bg-white/60"
              }`}
            >
              <div className="flex items-start gap-4">
                <span
                  className={`flex h-11 w-11 shrink-0 items-center justify-center rounded-control transition-colors duration-300 ${
                    selected ? "bg-ink text-amber" : "bg-white text-muted"
                  }`}
                >
                  <Icon size={20} aria-hidden />
                </span>
                <div>
                  <p className="font-mono text-xs font-semibold text-muted">Step 0{index + 1}</p>
                  <h3 className={`mt-1 text-lg font-bold ${selected ? "text-ink" : "text-charcoal/80"}`}>
                    {title}
                  </h3>
                  <div
                    className={`grid transition-all duration-300 ${
                      selected ? "mt-2 grid-rows-[1fr] opacity-100" : "grid-rows-[0fr] opacity-0"
                    }`}
                  >
                    <p className="overflow-hidden leading-7 text-charcoal/75">{body}</p>
                  </div>
                </div>
              </div>
              {selected && autoplay && !chosen ? (
                <span
                  key={`progress-${active}`}
                  aria-hidden
                  className="absolute inset-x-0 bottom-0 h-0.5 origin-left bg-amber"
                  style={
                    {
                      animation: `kp-progress ${STEP_MS}ms linear both`,
                      animationPlayState: paused ? "paused" : "running",
                    } as CSSProperties
                  }
                />
              ) : null}
            </button>
          );
        })}
      </div>

      <div className="relative h-[560px] overflow-hidden rounded-sheet bg-ink-deep p-6 sm:p-10">
        <div
          aria-hidden
          className="absolute inset-0 bg-[linear-gradient(to_right,rgb(255_255_255/0.05)_1px,transparent_1px),linear-gradient(to_bottom,rgb(255_255_255/0.05)_1px,transparent_1px)] bg-[size:40px_40px]"
        />
        {[<PortalScreen key="0" qrSvg={qrSvg} />, <PayScreen key="1" />, <PaidScreen key="2" />].map(
          (screen, index) => (
            <div
              key={index}
              role="tabpanel"
              id={`tour-panel-${index}`}
              aria-labelledby={`tour-tab-${index}`}
              aria-hidden={index !== active}
              className={`absolute inset-0 flex items-center justify-center p-6 transition-all duration-500 ease-out ${
                index === active ? "translate-y-0 opacity-100" : "pointer-events-none translate-y-3 opacity-0"
              }`}
            >
              {screen}
            </div>
          )
        )}
      </div>
    </div>
  );
}

/** Step 1: the business portal showing the request. */
function PortalScreen({ qrSvg }: { qrSvg: string }) {
  return (
    <div className="w-full max-w-[360px] overflow-hidden rounded-card bg-white text-ink shadow-raised">
      <div className="flex items-center gap-1.5 border-b border-line bg-paper px-4 py-2.5">
        <span className="h-2.5 w-2.5 rounded-full bg-line" />
        <span className="h-2.5 w-2.5 rounded-full bg-line" />
        <span className="h-2.5 w-2.5 rounded-full bg-line" />
        <span className="ml-3 truncate text-xs text-muted">kwanpay · Business portal</span>
      </div>
      <div className="p-6">
        <p className="text-sm text-muted">{PAID.business} asks for</p>
        <p className="mt-1 text-3xl font-extrabold tabular-nums">
          {PAID.asset} {PAID.amount}
        </p>
        <div
          aria-hidden
          className="mx-auto mt-5 w-40 [&_svg]:h-auto [&_svg]:w-full"
          dangerouslySetInnerHTML={{ __html: qrSvg }}
        />
        <p className="mt-5 flex items-center justify-center gap-2 text-sm text-muted">
          <Loader2 size={14} aria-hidden /> Waiting for the traveler to pay
        </p>
      </div>
    </div>
  );
}

/** Step 2: the traveler's app, about to pay. */
function PayScreen() {
  return (
    <div className="w-[290px] rounded-[2.5rem] bg-black p-2.5 shadow-raised">
      <div className="overflow-hidden rounded-[2rem] bg-paper px-5 pb-6 pt-9 text-ink">
        <p className="text-center text-sm font-semibold">Pay a business</p>
        <div className="mt-5 rounded-card bg-ink p-5 text-white">
          <p className="font-bold">{PAID.business}</p>
          <p className="text-xs text-white/60">{PAID.city}, Ghana</p>
          <p className="mt-4 text-3xl font-extrabold tabular-nums">
            {PAID.amount} <span className="text-lg font-bold">{PAID.asset}</span>
          </p>
          <p className="mt-3 font-mono text-[10px] text-white/45">KWP-REQ-44CEECAEDD93C4BE</p>
        </div>
        <div className="mt-5 rounded-full bg-amber py-3.5 text-center text-sm font-bold text-ink">
          Pay {PAID.amount} {PAID.asset}
        </div>
        <p className="mt-4 flex gap-2 text-[11px] leading-4 text-muted">
          <ShieldCheck size={14} className="mt-px shrink-0 text-success" aria-hidden />
          From your recoverable wallet. DFNS signs; KwanPay pays the network fee.
        </p>
      </div>
    </div>
  );
}

/** Step 3: both sides see Paid, with the Stellar record. */
function PaidScreen() {
  return (
    <div className="relative">
      <div className="w-[290px] rounded-[2.5rem] bg-black p-2.5 shadow-raised">
        <div className="flex flex-col items-center overflow-hidden rounded-[2rem] bg-paper px-6 pb-32 pt-12 text-center text-ink">
          <span className="flex h-16 w-16 items-center justify-center rounded-full bg-success text-white">
            <CheckCircle2 size={34} aria-hidden />
          </span>
          <p className="mt-5 text-xl font-extrabold">Payment successful</p>
          <p className="mt-1 text-sm text-muted">
            {PAID.asset} {PAID.amount} to {PAID.business}
          </p>
          <p className="mt-6 inline-flex items-center gap-1 text-xs font-semibold text-ink underline">
            View on Stellar <ArrowUpRight size={12} aria-hidden />
          </p>
        </div>
      </div>
      <div className="absolute -right-4 bottom-3 w-56 rounded-card border border-white/10 bg-ink-soft p-4 text-white shadow-raised sm:-right-20">
        <p className="text-xs text-white/60">Business portal</p>
        <p className="mt-1 flex items-center gap-2 font-semibold">
          <span className="h-2 w-2 rounded-full bg-success" /> Paid
        </p>
        <p className="mt-1 text-xs text-white/60">
          Confirmed on Stellar · ledger {PAID.ledger.toLocaleString("en-US")}
        </p>
      </div>
    </div>
  );
}
