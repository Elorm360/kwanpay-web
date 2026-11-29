"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { BedDouble, Car, Check, Compass, Loader2, UtensilsCrossed } from "lucide-react";

/** Everyday payments on a trip. Illustrative: not real customers. */
const scenarios = [
  {
    key: "ride",
    label: "Ride",
    icon: Car,
    business: "City Cab",
    place: "Accra, Ghana",
    what: "Airport to East Legon",
    amount: "12.00",
  },
  {
    key: "stay",
    label: "Stay",
    icon: BedDouble,
    business: "Coastline Lodge",
    place: "Cape Coast, Ghana",
    what: "2 nights, sea view",
    amount: "96.00",
  },
  {
    key: "tour",
    label: "Tour",
    icon: Compass,
    business: "Savannah Trails",
    place: "Nairobi, Kenya",
    what: "Day safari for 2",
    amount: "140.00",
  },
  {
    key: "food",
    label: "Food",
    icon: UtensilsCrossed,
    business: "Mama's Kitchen",
    place: "Lagos, Nigeria",
    what: "Dinner for 3",
    amount: "28.50",
  },
] as const;

type Phase = "ready" | "paying" | "paid";

// Auto-play timings (ms): look at the request, pay, enjoy the result.
const READY_MS = 1800;
const PAYING_MS = 1100;
const PAID_MS = 2600;

/**
 * The hero's phone: pick a payment, tap Pay, watch it go through. It plays
 * through the examples on its own until the visitor touches it, and never
 * auto-plays for people who prefer reduced motion.
 */
export default function HeroDemo() {
  const [index, setIndex] = useState(0);
  const [phase, setPhase] = useState<Phase>("ready");
  const [auto, setAuto] = useState(false);
  const [touched, setTouched] = useState(false);
  const payTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    const update = () => setAuto(!query.matches);
    update();
    query.addEventListener("change", update);
    return () => query.removeEventListener("change", update);
  }, []);

  const pay = useCallback(() => {
    setPhase("paying");
    if (payTimer.current) clearTimeout(payTimer.current);
    payTimer.current = setTimeout(() => setPhase("paid"), PAYING_MS);
  }, []);

  useEffect(() => () => {
    if (payTimer.current) clearTimeout(payTimer.current);
  }, []);

  // The auto-play loop: ready, then pay, then on to the next example.
  useEffect(() => {
    if (!auto || touched) return;
    const timer =
      phase === "ready"
        ? setTimeout(pay, READY_MS)
        : phase === "paid"
          ? setTimeout(() => {
              setIndex((i) => (i + 1) % scenarios.length);
              setPhase("ready");
            }, PAID_MS)
          : null;
    return () => {
      if (timer) clearTimeout(timer);
    };
  }, [auto, touched, phase, pay]);

  function choose(next: number) {
    setTouched(true);
    if (payTimer.current) clearTimeout(payTimer.current);
    setIndex(next);
    setPhase("ready");
  }

  function tapPay() {
    setTouched(true);
    if (phase === "paid") {
      setPhase("ready");
      return;
    }
    if (phase === "ready") pay();
  }

  const s = scenarios[index];
  const Icon = s.icon;

  return (
    <div className="relative mx-auto w-full max-w-[420px]">
      {/* Pick a payment */}
      <div className="mb-5 flex flex-wrap justify-center gap-1 sm:gap-2" role="group" aria-label="Try a payment">
        {scenarios.map((option, i) => {
          const OptionIcon = option.icon;
          const selected = i === index;
          return (
            <button
              key={option.key}
              type="button"
              onClick={() => choose(i)}
              aria-pressed={selected}
              className={`inline-flex items-center gap-1 rounded-full border px-2.5 py-2 text-[13px] font-semibold transition-all duration-200 sm:px-3.5 sm:text-sm ${
                selected
                  ? "border-amber bg-amber text-ink"
                  : "border-white/15 bg-white/5 text-white/75 hover:border-white/30 hover:text-white"
              }`}
            >
              <OptionIcon size={15} aria-hidden />
              {option.label}
            </button>
          );
        })}
      </div>

      {/* The phone */}
      <div className="relative mx-auto w-[290px] rounded-[2.75rem] bg-black p-2.5 shadow-[0_40px_80px_-30px_rgb(0_0_0/0.6)] ring-1 ring-white/10">
        <div className="relative h-[520px] overflow-hidden rounded-[2.25rem] bg-paper text-ink">
          <div aria-hidden className="absolute left-1/2 top-2.5 z-20 h-6 w-24 -translate-x-1/2 rounded-full bg-black" />

          <div className="flex h-full flex-col px-5 pb-6 pt-12">
            <p className="text-center text-sm font-semibold text-charcoal/80">Pay</p>

            {/* Request */}
            <div key={s.key} className="kp-fade-in mt-5 rounded-card bg-white p-5 shadow-card">
              <div className="flex items-center gap-3">
                <span className="flex h-11 w-11 items-center justify-center rounded-control bg-ink text-amber">
                  <Icon size={20} aria-hidden />
                </span>
                <div className="min-w-0">
                  <p className="truncate font-bold">{s.business}</p>
                  <p className="truncate text-xs text-muted">{s.place}</p>
                </div>
              </div>
              <p className="mt-5 text-xs font-medium text-muted">{s.what}</p>
              <p className="mt-1 text-[2.1rem] font-extrabold leading-none tabular-nums tracking-tight">
                <span className="mr-1.5 align-top text-base font-bold text-muted">USD</span>
                {s.amount}
              </p>
            </div>

            <div className="mt-auto">
              <button
                type="button"
                onClick={tapPay}
                disabled={phase === "paying"}
                className="flex w-full items-center justify-center gap-2 rounded-full bg-ink py-4 text-sm font-bold text-white transition-colors duration-200 hover:bg-ink-deep disabled:opacity-90"
              >
                {phase === "paying" ? (
                  <>
                    <Loader2 size={16} className="animate-spin" aria-hidden /> Paying…
                  </>
                ) : phase === "paid" ? (
                  "Try another"
                ) : (
                  `Pay USD ${s.amount}`
                )}
              </button>
              <p className="mt-3 text-center text-[11px] text-muted">Example payment · tap to try</p>
            </div>
          </div>

          {/* Paid */}
          <div
            aria-hidden={phase !== "paid"}
            className={`absolute inset-x-0 bottom-0 top-0 flex flex-col items-center justify-center bg-paper/95 px-6 text-center backdrop-blur-sm transition-all duration-500 ${
              phase === "paid" ? "opacity-100" : "pointer-events-none opacity-0"
            }`}
          >
            <span
              className={`flex h-20 w-20 items-center justify-center rounded-full bg-success text-white shadow-[0_12px_30px_-10px_rgb(30_142_90/0.7)] transition-transform duration-500 ${
                phase === "paid" ? "scale-100" : "scale-50"
              }`}
            >
              <Check size={40} strokeWidth={3} aria-hidden />
            </span>
            <p className="mt-6 text-2xl font-extrabold">Paid</p>
            <p className="mt-1 text-sm text-muted">
              USD {s.amount} to {s.business}
            </p>
            <p className="mt-6 rounded-full bg-white px-3 py-1.5 text-xs font-medium text-charcoal shadow-card">
              Receipt saved to your activity
            </p>
            <button
              type="button"
              onClick={tapPay}
              tabIndex={phase === "paid" ? 0 : -1}
              className="mt-6 px-4 py-3 text-sm font-semibold text-ink underline underline-offset-4"
            >
              Try another payment
            </button>
          </div>
        </div>
      </div>

      {/* The business side, as it lands */}
      <div
        aria-hidden={phase !== "paid"}
        className={`absolute -bottom-8 right-0 w-52 sm:bottom-10 xl:-right-8 rounded-card border border-white/10 bg-ink-soft p-4 text-white shadow-raised transition-all duration-500 sm:-right-14 ${
          phase === "paid" ? "translate-y-0 opacity-100" : "pointer-events-none translate-y-3 opacity-0"
        }`}
      >
        <p className="flex items-center gap-2 text-xs text-white/60">
          <span className="h-1.5 w-1.5 rounded-full bg-success" /> Just now
        </p>
        <p className="mt-1.5 text-sm font-semibold">{s.business} got paid</p>
        <p className="mt-0.5 text-sm text-white/70">USD {s.amount}, matched to the booking</p>
      </div>

      <p className="sr-only" aria-live="polite">
        {phase === "paid" ? `Paid USD ${s.amount} to ${s.business}.` : ""}
      </p>
    </div>
  );
}
