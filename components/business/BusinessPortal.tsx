"use client";

import { useCallback, useEffect, useState } from "react";
import type { Session } from "@supabase/supabase-js";
import { Clock, Loader2, Lock, LogOut, Mail, ShieldAlert } from "lucide-react";

import FormCard from "@/components/forms/FormCard";
import TextInput from "@/components/forms/TextInput";
import PaymentRequests from "@/components/business/PaymentRequests";
import RegisterBusinessForm from "@/components/business/RegisterBusinessForm";
import { getBrowserSupabase, portalError } from "@/lib/supabase-browser";

export type PortalBusiness = {
  id: string;
  display_name: string;
  status: "pending" | "approved" | "rejected" | "suspended";
  review_note: string | null;
  stellar_receiving_key: string | null;
  receiving_key_source: "provided" | "kwanpay" | null;
  city: string | null;
  country: string;
};

const buttonClass =
  "inline-flex items-center justify-center gap-2 rounded-full bg-ink px-6 py-3.5 text-[15px] font-semibold text-white transition-colors hover:bg-ink-deep disabled:opacity-60";

/**
 * The business portal: sign in with a KwanPay account, register the
 * business, wait for approval, then ask travelers for USDC payments.
 */
export default function BusinessPortal() {
  const supabase = getBrowserSupabase();
  const [session, setSession] = useState<Session | null | undefined>(undefined);
  const [business, setBusiness] = useState<PortalBusiness | null | undefined>(undefined);
  const [loadError, setLoadError] = useState<string | null>(null);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = supabase.auth.onAuthStateChange((_event, next) => setSession(next));
    return () => data.subscription.unsubscribe();
  }, [supabase]);

  const loadBusiness = useCallback(async () => {
    setLoadError(null);
    const { data, error } = await supabase
      .from("businesses")
      .select("id, display_name, status, review_note, stellar_receiving_key, receiving_key_source, city, country")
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
  }

  if (session === undefined) return <Loading label="Loading" />;
  if (!session) return <SignIn />;

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="text-sm font-semibold uppercase tracking-[0.2em] text-amber-deep">
            Business portal · Stellar Testnet
          </p>
          <h1 className="mt-2 text-3xl font-bold text-ink md:text-4xl">
            {business?.display_name ?? "Your business"}
          </h1>
        </div>
        <button
          onClick={signOut}
          className="inline-flex items-center gap-2 rounded-full border border-line bg-white px-4 py-2 text-sm font-semibold text-ink hover:border-ink/40"
        >
          <LogOut size={15} aria-hidden /> Sign out
        </button>
      </div>

      {loadError ? (
        <Notice tone="error" title="Something went wrong" body={loadError} />
      ) : business === undefined ? (
        <Loading label="Loading your business" />
      ) : business === null ? (
        <RegisterBusinessForm onRegistered={loadBusiness} defaultEmail={session.user.email ?? ""} />
      ) : business.status === "pending" ? (
        <Notice
          icon={Clock}
          title="We're reviewing your business"
          body="KwanPay checks every business before it can take payments. Once you're approved, this page sets up your receiving account on Stellar and you can start asking for payments."
        />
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
      ) : (
        <PaymentRequests business={business} />
      )}
    </div>
  );
}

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
    <div className="space-y-6">
      <div>
        <p className="text-sm font-semibold uppercase tracking-[0.2em] text-amber-deep">Business portal</p>
        <h1 className="mt-2 text-3xl font-bold text-ink md:text-4xl">Get paid by travelers in USDC</h1>
        <p className="mt-3 leading-7 text-charcoal/75">
          Sign in with your KwanPay account to register your business, then show travelers a QR
          code to pay. Payments settle on the Stellar network, straight to your business account.
        </p>
      </div>
      <FormCard>
        <form onSubmit={submit} className="space-y-5">
          <TextInput label="Email" icon={Mail} type="email" value={email} onChange={setEmail} required autoComplete="email" />
          <TextInput label="Password" icon={Lock} type="password" value={password} onChange={setPassword} required autoComplete="current-password" />
          {error ? <p className="text-sm font-semibold text-red-700">{error}</p> : null}
          <button type="submit" disabled={busy} className={buttonClass}>
            {busy ? <Loader2 size={16} className="animate-spin" aria-hidden /> : null}
            {busy ? "Signing in…" : "Sign in"}
          </button>
          <p className="text-sm text-charcoal/70">
            No account yet? Create one in the KwanPay app, then sign in here with the same email.
            Forgot your password? Reset it from the app&apos;s sign-in screen.
          </p>
        </form>
      </FormCard>
    </div>
  );
}

/** First visit after approval: KwanPay opens the business's DFNS wallet. */
function ReceivingSetup({ onReady }: { onReady: () => void }) {
  const supabase = getBrowserSupabase();
  const [error, setError] = useState<string | null>(null);

  const run = useCallback(async () => {
    setError(null);
    const { data, error: invokeError } = await supabase.functions.invoke("dfns-wallet", {
      body: { action: "ensure-business-wallet" },
    });
    if (invokeError || !data?.address) {
      let message = "We couldn't set up your receiving account. Try again in a moment.";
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
        <Notice tone="error" title="Receiving account not ready" body={error} />
        <button onClick={run} className={buttonClass}>Try again</button>
      </div>
    );
  }
  return (
    <Loading label="You're approved. Opening your receiving account on Stellar; KwanPay pays the network reserves. This takes a few seconds." />
  );
}

export function Loading({ label }: { label: string }) {
  return (
    <div className="flex items-center gap-3 rounded-card border border-line bg-white p-6 text-charcoal shadow-card">
      <Loader2 size={18} className="shrink-0 animate-spin text-amber-deep" aria-hidden />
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
        <Icon size={20} className={tone === "error" ? "text-red-700" : "text-amber-deep"} aria-hidden />
        <div>
          <h2 className="font-bold text-ink">{title}</h2>
          <p className="mt-1 leading-7 text-charcoal/80">{body}</p>
        </div>
      </div>
    </div>
  );
}

export { portalError };
