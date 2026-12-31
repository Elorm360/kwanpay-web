"use client";

import { useCallback, useEffect, useState } from "react";
import type { Session } from "@supabase/supabase-js";
import {
  BadgeCheck,
  Check,
  Clock,
  FlaskConical,
  History,
  Loader2,
  Lock,
  LogOut,
  Mail,
  QrCode,
  ShieldAlert,
} from "lucide-react";

import TextInput from "@/components/forms/TextInput";
import PaymentRequests from "@/components/business/PaymentRequests";
import Statements from "@/components/business/Statements";
import RegisterBusinessForm from "@/components/business/RegisterBusinessForm";
import { getBrowserSupabase, portalError } from "@/lib/supabase-browser";

export type PortalBusiness = {
  id: string;
  display_name: string;
  status: "pending" | "approved" | "rejected" | "suspended";
  review_note: string | null;
  stellar_receiving_key: string | null;
  receiving_key_source: "provided" | "kwanpay" | "owner" | null;
  city: string | null;
  country: string;
  created_at: string;
};

export const buttonClass =
  "inline-flex items-center justify-center gap-2 rounded-full bg-ink px-6 py-3.5 text-[15px] font-semibold text-white transition-colors hover:bg-ink-deep disabled:opacity-60";

const STATUS_CHIP: Record<PortalBusiness["status"], { label: string; className: string }> = {
  approved: { label: "Approved", className: "bg-success/10 text-success" },
  pending: { label: "In review", className: "bg-amber-tint text-amber-ink" },
  rejected: { label: "Not approved", className: "bg-red-50 text-red-700" },
  suspended: { label: "Paused", className: "bg-red-50 text-red-700" },
};

/**
 * The business portal: sign in with a KwanPay account, register the
 * business, wait for approval, then ask travelers for payments with a code.
 */
export default function BusinessPortal() {
  const supabase = getBrowserSupabase();
  const [session, setSession] = useState<Session | null | undefined>(undefined);
  const [business, setBusiness] = useState<PortalBusiness | null | undefined>(undefined);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [showStatements, setShowStatements] = useState(false);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = supabase.auth.onAuthStateChange((_event, next) => setSession(next));
    return () => data.subscription.unsubscribe();
  }, [supabase]);

  const loadBusiness = useCallback(async () => {
    setLoadError(null);
    const { data, error } = await supabase
      .from("businesses")
      .select("id, display_name, status, review_note, stellar_receiving_key, receiving_key_source, city, country, created_at")
      .maybeSingle();
    if (error) {
      setLoadError("We couldn't load your business. Refresh to try again.");
      return;
    }
    setBusiness((data as PortalBusiness | null) ?? null);
  }, [supabase]);

  useEffect(() => {
    if (!session) return;
    // Started from a callback so state is set when the data arrives.
    Promise.resolve().then(loadBusiness);
  }, [session, loadBusiness]);

  async function signOut() {
    await supabase.auth.signOut();
    setBusiness(undefined);
    setShowStatements(false);
  }

  if (session === undefined) return <Loading label="Loading" />;
  if (!session) return <SignIn />;

  const chip = business ? STATUS_CHIP[business.status] : null;

  return (
    <div className="space-y-6">
      <header className="flex flex-wrap items-start justify-between gap-4 print:hidden">
        <div className="min-w-0">
          <div className="flex flex-wrap items-center gap-2">
            <p className="text-sm font-semibold text-muted">Business portal</p>
            <span className="inline-flex items-center gap-1 rounded-full bg-ink/5 px-2.5 py-0.5 text-xs font-semibold text-ink">
              <FlaskConical size={12} aria-hidden /> Test mode
            </span>
          </div>
          <div className="mt-2 flex flex-wrap items-center gap-3">
            <h1 className="truncate text-3xl font-extrabold tracking-tight text-ink md:text-4xl">
              {business?.display_name ?? "Your business"}
            </h1>
            {chip ? (
              <span className={`rounded-full px-3 py-1 text-xs font-bold ${chip.className}`}>{chip.label}</span>
            ) : null}
          </div>
          <p className="mt-1 text-sm text-muted">{session.user.email}</p>
        </div>
        <button
          onClick={signOut}
          className="inline-flex items-center gap-2 rounded-full border border-line bg-white px-4 py-2 text-sm font-semibold text-ink hover:border-ink/40"
        >
          <LogOut size={15} aria-hidden /> Sign out
        </button>
      </header>

      {loadError ? (
        <Notice tone="error" title="Something went wrong" body={loadError} />
      ) : business === undefined ? (
        <Loading label="Loading your business" />
      ) : business === null ? (
        <RegisterBusinessForm onRegistered={loadBusiness} defaultEmail={session.user.email ?? ""} />
      ) : business.status === "pending" ? (
        <ReviewTracker onCheck={loadBusiness} />
      ) : business.status === "rejected" ? (
        <Notice
          tone="error"
          title="Your application wasn't approved"
          body={business.review_note ?? "Contact KwanPay for details."}
        />
      ) : business.status === "suspended" ? (
        <Notice
          tone="error"
          title="Payments are paused for your business"
          body={business.review_note ?? "Contact KwanPay to restore payments."}
        />
      ) : !business.stellar_receiving_key ? (
        <ReceivingSetup onReady={loadBusiness} />
      ) : showStatements ? (
        <Statements business={business} onBack={() => setShowStatements(false)} />
      ) : (
        <PaymentRequests business={business} onStatements={() => setShowStatements(true)} />
      )}
    </div>
  );
}

const signInPoints = [
  { icon: QrCode, text: "Show a payment code for any amount" },
  { icon: BadgeCheck, text: "See it marked Paid within seconds" },
  { icon: History, text: "Keep every payment matched to its booking" },
];

function SignIn() {
  const supabase = getBrowserSupabase();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    const { error: signInError } = await supabase.auth.signInWithPassword({
      email: email.trim(),
      password,
    });
    setBusy(false);
    if (signInError) setError("That email and password don't match a KwanPay account.");
  }

  return (
    <div className="grid grid-cols-1 items-start gap-10 lg:grid-cols-[0.9fr_1.1fr] lg:gap-14">
      <div className="lg:pt-6">
        <p className="text-sm font-semibold text-muted">Business portal</p>
        <h1 className="mt-2 text-balance text-4xl font-extrabold tracking-tight text-ink md:text-5xl">
          Sign in to your business
        </h1>
        <p className="mt-4 leading-7 text-charcoal/75">
          Take payments from travelers from the phone, tablet or laptop you already have.
        </p>
        <ul className="mt-8 space-y-4">
          {signInPoints.map(({ icon: Icon, text }) => (
            <li key={text} className="flex items-center gap-3 text-charcoal">
              <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-control bg-ink text-amber">
                <Icon size={17} aria-hidden />
              </span>
              {text}
            </li>
          ))}
        </ul>
      </div>

      <div className="rounded-sheet border border-line bg-white p-6 shadow-raised sm:p-8">
        <form onSubmit={submit} className="space-y-5">
          <TextInput label="Email" icon={Mail} type="email" value={email} onChange={setEmail} required autoComplete="email" />
          <TextInput label="Password" icon={Lock} type="password" value={password} onChange={setPassword} required autoComplete="current-password" />
          {error ? (
            <p role="alert" className="rounded-control bg-red-50 px-4 py-3 text-sm font-semibold text-red-700">
              {error}
            </p>
          ) : null}
          <button type="submit" disabled={busy} className={`${buttonClass} w-full`}>
            {busy ? <Loader2 size={16} className="animate-spin" aria-hidden /> : null}
            {busy ? "Signing in…" : "Sign in"}
          </button>
        </form>
        <div className="mt-6 space-y-2 border-t border-line pt-5 text-sm text-charcoal/70">
          <p>
            <span className="font-semibold text-ink">New here?</span> Create an account in the KwanPay
            app, then sign in with the same email to register your business.
          </p>
          <p>
            <span className="font-semibold text-ink">Forgot your password?</span> Reset it from the
            app&apos;s sign-in screen.
          </p>
        </div>
      </div>
    </div>
  );
}

/** Waiting for KwanPay to check the business: where they are in the process. */
function ReviewTracker({ onCheck }: { onCheck: () => Promise<void> }) {
  const [checking, setChecking] = useState(false);
  const steps = [
    { title: "Business registered", body: "We have your details.", state: "done" },
    {
      title: "We're checking your business",
      body: "KwanPay reviews every business before it can take payments, so travelers can trust the name they see. Come back to this page; it opens your payments as soon as you're approved.",
      state: "current",
    },
    { title: "Start taking payments", body: "Show your first payment code.", state: "next" },
  ] as const;

  return (
    <section className="rounded-sheet border border-line bg-white p-6 shadow-card sm:p-8">
      <h2 className="text-xl font-bold text-ink">You&apos;re almost ready</h2>
      <ol className="mt-6 space-y-0">
        {steps.map((step, index) => (
          <li key={step.title} className="relative flex gap-4 pb-6 last:pb-0">
            {index < steps.length - 1 ? (
              <span aria-hidden className="absolute left-[15px] top-8 h-[calc(100%-2rem)] w-0.5 bg-line" />
            ) : null}
            <span
              className={`relative flex h-8 w-8 shrink-0 items-center justify-center rounded-full ${
                step.state === "done"
                  ? "bg-success text-white"
                  : step.state === "current"
                    ? "bg-amber-tint text-amber-ink ring-2 ring-amber"
                    : "bg-paper text-muted"
              }`}
            >
              {step.state === "done" ? (
                <Check size={16} strokeWidth={3} aria-hidden />
              ) : step.state === "current" ? (
                <Clock size={16} aria-hidden />
              ) : (
                <span className="text-sm font-bold">{index + 1}</span>
              )}
            </span>
            <div>
              <p className={`font-semibold ${step.state === "next" ? "text-muted" : "text-ink"}`}>
                {step.title}
                {step.state === "current" ? <span className="sr-only"> (in progress)</span> : null}
              </p>
              <p className="mt-0.5 leading-7 text-charcoal/75">{step.body}</p>
            </div>
          </li>
        ))}
      </ol>
      <button
        type="button"
        disabled={checking}
        onClick={async () => {
          setChecking(true);
          await onCheck();
          setChecking(false);
        }}
        className="mt-6 inline-flex items-center gap-2 rounded-full border border-line px-5 py-2.5 text-sm font-semibold text-ink hover:border-ink/40 disabled:opacity-60"
      >
        {checking ? <Loader2 size={14} className="animate-spin" aria-hidden /> : null}
        {checking ? "Checking…" : "Check again"}
      </button>
    </section>
  );
}

/** First visit after approval: payments are set to land in the owner's wallet. */
function ReceivingSetup({ onReady }: { onReady: () => void }) {
  const supabase = getBrowserSupabase();
  const [error, setError] = useState<string | null>(null);

  const run = useCallback(async () => {
    setError(null);
    const { data, error: invokeError } = await supabase.functions.invoke("dfns-wallet", {
      body: { action: "ensure-business-wallet" },
    });
    if (invokeError || !data?.address) {
      let message = "We couldn't get your account ready. Try again in a moment.";
      const context = (invokeError as { context?: Response } | null)?.context;
      if (context && typeof context.json === "function") {
        const body = await context.json().catch(() => null);
        if (body?.error) message = String(body.error);
      }
      setError(message);
      return;
    }
    onReady();
  }, [supabase, onReady]);

  useEffect(() => {
    Promise.resolve().then(run);
  }, [run]);

  if (error) {
    return (
      <div className="space-y-4">
        <Notice tone="error" title="Your account isn't ready yet" body={error} />
        <button onClick={run} className={buttonClass}>Try again</button>
      </div>
    );
  }
  return <Loading label="You're approved! Getting your account ready to receive payments. This takes a few seconds." />;
}

export function Loading({ label }: { label: string }) {
  return (
    <div className="flex items-center gap-3 rounded-card border border-line bg-white p-6 text-charcoal shadow-card">
      <Loader2 size={18} className="shrink-0 animate-spin text-amber-ink" aria-hidden />
      <p>{label}</p>
    </div>
  );
}

export function Notice({
  title,
  body,
  tone = "info",
  icon: Icon = ShieldAlert,
}: {
  title: string;
  body: string;
  tone?: "info" | "error";
  icon?: typeof ShieldAlert;
}) {
  return (
    <div
      className={`rounded-card border p-6 shadow-card ${
        tone === "error" ? "border-red-200 bg-red-50" : "border-line bg-white"
      }`}
    >
      <div className="flex gap-3">
        <Icon size={20} className={tone === "error" ? "text-red-700" : "text-amber-ink"} aria-hidden />
        <div>
          <h2 className="font-bold text-ink">{title}</h2>
          <p className="mt-1 leading-7 text-charcoal/80">{body}</p>
        </div>
      </div>
    </div>
  );
}

export { portalError };
