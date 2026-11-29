"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { Check, Loader2, QrCode, Receipt } from "lucide-react";

/** Example requests a guesthouse might make. Illustrative, not real customers. */
const examples = [
  { what: "Airport pickup, 2 people", booking: "BK-2041", amount: "25.00" },
  { what: "2 nights, sea view room", booking: "BK-2042", amount: "96.00" },
  { what: "Castle tour, 4 people", booking: "BK-2043", amount: "60.00" },
];

const startingToday = [
  { what: "Kakum walkway, 1 person", booking: "BK-2038", amount: "18.00" },
  { what: "Dinner for 3", booking: "BK-2039", amount: "28.50" },
];

type Phase = "form" | "waiting" | "paid";

// Auto-play timings (ms).
const FORM_MS = 2000;
const WAITING_MS = 2400;
const PAID_MS = 2800;

const money = (n: number) => n.toFixed(2);

/**
 * The business side of a payment, in the hero: fill in a request, show the
 * code, watch it get paid and land in today's list. Plays on its own until
 * the visitor touches it; no auto-play with reduced motion.
 */
export default function BusinessDemo() {
  const [index, setIndex] = useState(0);
  const [phase, setPhase] = useState<Phase>("form");
  const [received, setReceived] = useState(startingToday);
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

  useEffect(() => () => {
    if (payTimer.current) clearTimeout(payTimer.current);
  }, []);

  const example = examples[index];

  const markPaid = useCallback(() => {
    setPhase("paid");
    setReceived((list) => [example, ...list]);
  }, [example]);

  const showCode = useCallback(() => {
    setPhase("waiting");
    if (payTimer.current) clearTimeout(payTimer.current);
    // In real life the traveler scans and pays; here it arrives on its own.
    payTimer.current = setTimeout(markPaid, WAITING_MS);
  }, [markPaid]);

  const next = useCallback(() => {
    setIndex((i) => {
      const n = (i + 1) % examples.length;
      // A new round of examples starts a fresh day.
      if (n === 0) setReceived(startingToday);
      return n;
    });
    setPhase("form");
  }, []);

  useEffect(() => {
    if (!auto || touched) return;
    const timer =
      phase === "form" ? setTimeout(showCode, FORM_MS) : phase === "paid" ? setTimeout(next, PAID_MS) : null;
    return () => {
      if (timer) clearTimeout(timer);
    };
  }, [auto, touched, phase, showCode, next]);

  function onMain() {
    setTouched(true);
    if (phase === "form") showCode();
    else if (phase === "paid") next();
  }

  const total = received.reduce((sum, r) => sum + Number(r.amount), 0);

  return (
    <div className="relative mx-auto w-full max-w-[440px]">
      {/* The portal window */}
      <div className="overflow-hidden rounded-sheet bg-white text-ink shadow-[0_40px_80px_-30px_rgb(0_0_0/0.6)] ring-1 ring-white/10">
        <div className="flex items-center gap-1.5 border-b border-line bg-paper px-5 py-3">
          <span className="h-2.5 w-2.5 rounded-full bg-line" />
          <span className="h-2.5 w-2.5 rounded-full bg-line" />
          <span className="h-2.5 w-2.5 rounded-full bg-line" />
          <span className="ml-3 truncate text-xs font-medium text-muted">Coastline Lodge · Payments</span>
        </div>

        <div className="relative h-[300px] p-6">
          {/* 1. Ask for a payment */}
          <div
            aria-hidden={phase !== "form"}
            className={`absolute inset-0 p-6 transition-all duration-500 ${
              phase === "form" ? "opacity-100" : "pointer-events-none -translate-y-2 opacity-0"
            }`}
          >
            <p className="font-bold">Ask for a payment</p>
            <div className="mt-4 space-y-3">
              <Field label="Amount" value={`USD ${example.amount}`} strong />
              <Field label="What it's for" value={example.what} />
              <Field label="Booking" value={example.booking} />
            </div>
          </div>

          {/* 2. The code, waiting */}
          <div
            aria-hidden={phase !== "waiting"}
            className={`absolute inset-0 flex flex-col items-center justify-center p-6 text-center transition-all duration-500 ${
              phase === "waiting" ? "opacity-100" : "pointer-events-none translate-y-2 opacity-0"
            }`}
          >
            <p className="text-2xl font-extrabold tabular-nums">USD {example.amount}</p>
            <p className="text-xs text-muted">{example.what}</p>
            <span className="relative mt-4 flex h-28 w-28 items-center justify-center rounded-control border-2 border-ink/80">
              <QrCode size={84} strokeWidth={1.25} aria-hidden />
            </span>
            <p className="mt-4 flex items-center gap-2 text-sm text-muted">
              <Loader2 size={14} className="animate-spin" aria-hidden /> Waiting for the traveler to pay
            </p>
          </div>

          {/* 3. Paid */}
          <div
            aria-hidden={phase !== "paid"}
            className={`absolute inset-0 flex flex-col items-center justify-center p-6 text-center transition-all duration-500 ${
              phase === "paid" ? "opacity-100" : "pointer-events-none opacity-0"
            }`}
          >
            <span
              className={`flex h-16 w-16 items-center justify-center rounded-full bg-success text-white transition-transform duration-500 ${
                phase === "paid" ? "scale-100" : "scale-50"
              }`}
            >
              <Check size={32} strokeWidth={3} aria-hidden />
            </span>
            <p className="mt-4 text-xl font-extrabold">Paid</p>
            <p className="text-sm text-muted">
              USD {example.amount} · {example.booking}
            </p>
          </div>
        </div>

        <div className="border-t border-line px-6 pb-6 pt-4">
          <button
            type="button"
            onClick={onMain}
            disabled={phase === "waiting"}
            className="flex w-full items-center justify-center gap-2 rounded-full bg-ink py-3.5 text-sm font-bold text-white transition-colors duration-200 hover:bg-ink-deep disabled:opacity-80"
          >
            {phase === "form" ? "Show payment code" : phase === "waiting" ? "Waiting…" : "New request"}
          </button>
          <p className="mt-2.5 text-center text-[11px] text-muted">Example · tap to try</p>
        </div>
      </div>

      {/* Today's payments */}
      <div className="relative mx-auto -mt-3 w-[92%] rounded-card border border-white/10 bg-ink-soft p-5 text-white shadow-raised">
        <div className="flex items-baseline justify-between">
          <p className="text-sm text-white/60">Received today</p>
          <p key={total} className="kp-fade-in text-lg font-extrabold tabular-nums">USD {money(total)}</p>
        </div>
        <ul className="mt-3 space-y-2">
          {received.slice(0, 3).map((r, i) => (
            <li
              key={`${r.booking}-${i === 0 ? phase : "x"}`}
              className={`flex items-center gap-3 ${i === 0 && phase === "paid" ? "kp-rise" : ""}`}
            >
              <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-white/10 text-amber">
                <Receipt size={14} aria-hidden />
              </span>
              <span className="min-w-0 flex-1 truncate text-sm text-white/80">
                {r.booking} · {r.what}
              </span>
              <span className="text-sm font-semibold tabular-nums text-[#5fd39a]">+{r.amount}</span>
            </li>
          ))}
        </ul>
      </div>

      <p className="sr-only" aria-live="polite">
        {phase === "paid" ? `Paid USD ${example.amount} for booking ${example.booking}.` : ""}
      </p>
    </div>
  );
}

function Field({ label, value, strong = false }: { label: string; value: string; strong?: boolean }) {
  return (
    <div className="rounded-control border border-line px-4 py-2.5">
      <p className="text-[11px] font-medium text-muted">{label}</p>
      <p className={strong ? "text-xl font-extrabold tabular-nums" : "text-sm font-semibold"}>{value}</p>
    </div>
  );
}
