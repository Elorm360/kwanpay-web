"use client";

import { useCallback, useEffect, useState } from "react";
import QRCode from "qrcode";
import { CheckCircle2, Clock, DollarSign, ExternalLink, FileText, Loader2, Ticket, X } from "lucide-react";

import FormCard from "@/components/forms/FormCard";
import SelectInput from "@/components/forms/SelectInput";
import TextInput from "@/components/forms/TextInput";
import type { PortalBusiness } from "@/components/business/BusinessPortal";
import { getBrowserSupabase, portalError, TESTNET_EXPLORER } from "@/lib/supabase-browser";

type PaymentRequest = {
  id: string;
  reference: string;
  amount: number;
  description: string | null;
  booking_reference: string | null;
  sep7_uri: string;
  status: "open" | "paid" | "cancelled";
  expires_at: string;
  paid_tx_hash: string | null;
  paid_at: string | null;
  created_at: string;
};

const EXPIRY = [
  ["15 minutes", 15],
  ["30 minutes", 30],
  ["1 hour", 60],
  ["1 day", 1440],
] as const;

const COLUMNS =
  "id, reference, amount, description, booking_reference, sep7_uri, status, expires_at, paid_tx_hash, paid_at, created_at";

function shown(r: PaymentRequest): "open" | "paid" | "cancelled" | "expired" {
  if (r.status === "open" && new Date(r.expires_at).getTime() <= Date.now()) return "expired";
  return r.status;
}

const STATUS_STYLE = {
  open: "bg-amber-tint text-amber-deep",
  paid: "bg-success/10 text-success",
  cancelled: "bg-slate-100 text-slate-600",
  expired: "bg-slate-100 text-slate-600",
} as const;

function money(amount: number) {
  return `${Number(amount).toFixed(2)} USDC`;
}

export default function PaymentRequests({ business }: { business: PortalBusiness }) {
  const supabase = getBrowserSupabase();
  const [requests, setRequests] = useState<PaymentRequest[]>([]);
  const [activeId, setActiveId] = useState<string | null>(null);

  const load = useCallback(async () => {
    const { data } = await supabase
      .from("payment_requests")
      .select(COLUMNS)
      .order("created_at", { ascending: false })
      .limit(20);
    if (data) setRequests(data as PaymentRequest[]);
  }, [supabase]);

  useEffect(() => {
    Promise.resolve().then(load);
  }, [load]);

  const active = requests.find((r) => r.id === activeId) ?? null;

  // While a request is open on screen, ask KwanPay every few seconds to look
  // on Stellar for a payment with this request's memo, from any Stellar
  // wallet, then reload. The status only changes after KwanPay has verified
  // the payment on Stellar.
  const activeReference = active && shown(active) === "open" ? active.reference : null;
  useEffect(() => {
    if (!activeReference) return;
    let busy = false;
    const timer = setInterval(async () => {
      if (busy) return;
      busy = true;
      try {
        await supabase.functions.invoke("dfns-wallet", {
          body: { action: "check-request", reference: activeReference },
        });
      } catch {
        // Try again on the next tick.
      } finally {
        busy = false;
        await load();
      }
    }, 5000);
    return () => clearInterval(timer);
  }, [activeReference, load, supabase]);

  return (
    <div className="space-y-6">
      <div className="rounded-card border border-line bg-white p-5 text-sm leading-6 text-charcoal/80 shadow-card">
        Payments arrive in your Stellar account{" "}
        <a
          href={`${TESTNET_EXPLORER}/account/${business.stellar_receiving_key}`}
          target="_blank"
          rel="noopener noreferrer"
          className="font-semibold text-ink underline"
        >
          {business.stellar_receiving_key!.slice(0, 6)}…{business.stellar_receiving_key!.slice(-6)}
        </a>
        {business.receiving_key_source === "kwanpay"
          ? ", held for you by DFNS and opened by KwanPay."
          : "."}{" "}
        This is the Stellar test network: test USDC with no real value.
      </div>

      {active ? (
        <ActiveRequest
          request={active}
          businessName={business.display_name}
          onClose={() => setActiveId(null)}
          onChanged={load}
        />
      ) : (
        <NewRequestForm
          onCreated={async (id) => {
            await load();
            setActiveId(id);
          }}
        />
      )}

      {requests.length > 0 ? (
        <section className="rounded-card border border-line bg-white p-6 shadow-card">
          <h2 className="text-lg font-bold text-ink">Recent requests</h2>
          <ul className="mt-4 divide-y divide-line">
            {requests.map((r) => {
              const status = shown(r);
              return (
                <li key={r.id} className="flex flex-wrap items-center justify-between gap-3 py-3">
                  <button onClick={() => setActiveId(r.id)} className="text-left">
                    <p className="font-semibold text-ink">
                      {money(r.amount)}
                      {r.booking_reference ? ` · ${r.booking_reference}` : ""}
                    </p>
                    <p className="text-sm text-charcoal/70">
                      {r.description ?? r.reference} ·{" "}
                      {new Date(r.created_at).toLocaleString("en-GB", { dateStyle: "medium", timeStyle: "short" })}
                    </p>
                  </button>
                  <span className={`rounded-full px-3 py-1 text-xs font-bold capitalize ${STATUS_STYLE[status]}`}>
                    {status}
                  </span>
                </li>
              );
            })}
          </ul>
        </section>
      ) : null}
    </div>
  );
}

function NewRequestForm({ onCreated }: { onCreated: (id: string) => void }) {
  const supabase = getBrowserSupabase();
  const [amount, setAmount] = useState("");
  const [description, setDescription] = useState("");
  const [booking, setBooking] = useState("");
  const [expiry, setExpiry] = useState<string>(EXPIRY[1][0]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    const value = Number(amount);
    if (!(value > 0)) {
      setError("Enter an amount greater than zero.");
      return;
    }
    setBusy(true);
    setError(null);
    const { data, error: rpcError } = await supabase.rpc("create_payment_request", {
      p_amount: value,
      p_description: description.trim() || null,
      p_booking_reference: booking.trim() || null,
      p_expires_in_minutes: EXPIRY.find(([label]) => label === expiry)?.[1] ?? 30,
    });
    setBusy(false);
    if (rpcError || !data) {
      setError(portalError(rpcError, "We couldn't create the request. Try again."));
      return;
    }
    setAmount("");
    setDescription("");
    setBooking("");
    onCreated((data as { id: string }).id);
  }

  return (
    <FormCard>
      <h2 className="text-xl font-bold text-ink">Ask for a payment</h2>
      <p className="mt-2 leading-7 text-charcoal/75">
        Create a request and show the QR code. The traveler scans it in the KwanPay app and pays in
        USDC; this page updates as soon as the payment is confirmed on Stellar.
      </p>
      <form onSubmit={submit} className="mt-6 grid gap-5 sm:grid-cols-2">
        <TextInput label="Amount (USDC)" icon={DollarSign} type="number" value={amount} onChange={setAmount} required placeholder="25.00" />
        <SelectInput label="Valid for" icon={Clock} options={EXPIRY.map(([l]) => l)} value={expiry} onChange={setExpiry} />
        <TextInput label="What it's for" icon={FileText} value={description} onChange={setDescription} optional maxLength={300} placeholder="Airport pickup, 2 people" />
        <TextInput label="Booking reference" icon={Ticket} value={booking} onChange={setBooking} optional maxLength={40} />
        {error ? <p className="text-sm font-semibold text-red-700 sm:col-span-2">{error}</p> : null}
        <div className="sm:col-span-2">
          <button
            type="submit"
            disabled={busy}
            className="inline-flex items-center justify-center gap-2 rounded-full bg-amber px-6 py-3.5 text-[15px] font-semibold text-ink transition-colors hover:bg-amber-deep hover:text-white disabled:opacity-60"
          >
            {busy ? <Loader2 size={16} className="animate-spin" aria-hidden /> : null}
            {busy ? "Creating…" : "Create QR code"}
          </button>
        </div>
      </form>
    </FormCard>
  );
}

function ActiveRequest({
  request,
  businessName,
  onClose,
  onChanged,
}: {
  request: PaymentRequest;
  businessName: string;
  onClose: () => void;
  onChanged: () => void;
}) {
  const supabase = getBrowserSupabase();
  const [qr, setQr] = useState<string | null>(null);
  const [cancelling, setCancelling] = useState(false);
  const status = shown(request);

  useEffect(() => {
    QRCode.toDataURL(request.sep7_uri, { margin: 1, width: 320, errorCorrectionLevel: "M" })
      .then(setQr)
      .catch(() => setQr(null));
  }, [request.sep7_uri]);

  async function cancel() {
    setCancelling(true);
    await supabase.rpc("cancel_payment_request", { p_request_id: request.id });
    setCancelling(false);
    onChanged();
  }

  return (
    <section className="rounded-sheet border border-line bg-white p-6 shadow-card md:p-10">
      <div className="flex items-start justify-between gap-4">
        <div>
          <p className="text-sm font-semibold text-charcoal/70">{businessName} asks for</p>
          <p className="mt-1 text-4xl font-bold text-ink">{money(request.amount)}</p>
          {request.description ? <p className="mt-1 text-charcoal/80">{request.description}</p> : null}
          {request.booking_reference ? (
            <p className="mt-1 text-sm text-charcoal/70">Booking {request.booking_reference}</p>
          ) : null}
        </div>
        <button onClick={onClose} aria-label="Close" className="rounded-full p-2 text-charcoal/60 hover:bg-slate-100">
          <X size={20} aria-hidden />
        </button>
      </div>

      {status === "paid" ? (
        <div className="mt-8 rounded-card bg-success/10 p-6 text-center">
          <CheckCircle2 size={44} className="mx-auto text-success" aria-hidden />
          <p className="mt-3 text-xl font-bold text-ink">Paid</p>
          <p className="mt-1 text-charcoal/80">Confirmed on the Stellar network.</p>
          {request.paid_tx_hash ? (
            <a
              href={`${TESTNET_EXPLORER}/tx/${request.paid_tx_hash}`}
              target="_blank"
              rel="noopener noreferrer"
              className="mt-4 inline-flex items-center gap-2 font-semibold text-ink underline"
            >
              View the payment on Stellar <ExternalLink size={15} aria-hidden />
            </a>
          ) : null}
        </div>
      ) : status === "open" ? (
        <div className="mt-8 flex flex-col items-center gap-4 text-center">
          {qr ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={qr} alt="Payment QR code" width={320} height={320} className="rounded-card border border-line" />
          ) : (
            <div className="flex h-[320px] w-[320px] items-center justify-center rounded-card border border-line">
              <Loader2 className="animate-spin text-amber-deep" aria-hidden />
            </div>
          )}
          <p className="flex items-center gap-2 text-sm text-charcoal/80">
            <Loader2 size={14} className="animate-spin" aria-hidden /> Waiting for the traveler to pay
          </p>
          <p className="text-sm text-charcoal/70">
            Scan with the KwanPay app or any Stellar wallet that reads payment QR codes, or enter the code{" "}
            <span className="font-mono font-semibold text-ink">{request.reference}</span> in KwanPay.
            Valid until {new Date(request.expires_at).toLocaleTimeString("en-GB", { timeStyle: "short" })}.
          </p>
          <button
            onClick={cancel}
            disabled={cancelling}
            className="rounded-full border border-line px-5 py-2.5 text-sm font-semibold text-ink hover:border-ink/40 disabled:opacity-60"
          >
            {cancelling ? "Cancelling…" : "Cancel request"}
          </button>
        </div>
      ) : (
        <p className="mt-8 rounded-card bg-slate-50 p-6 text-center text-charcoal/80">
          This request is {status}. Create a new one to ask for payment again.
        </p>
      )}
    </section>
  );
}
