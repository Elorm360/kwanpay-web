"use client";

import { useCallback, useEffect, useState } from "react";
import QRCode from "qrcode";
import {
  CheckCircle2,
  Clock,
  DollarSign,
  ExternalLink,
  FileSpreadsheet,
  FileText,
  Inbox,
  Loader2,
  Maximize2,
  Plus,
  Ticket,
  X,
} from "lucide-react";

import SelectInput from "@/components/forms/SelectInput";
import TextInput from "@/components/forms/TextInput";
import type { PortalBusiness } from "@/components/business/BusinessPortal";
import {
  formatUsdc,
  shownStatus,
  STATUS_LABEL,
  summarizeToday,
  type ShownStatus,
} from "@/lib/payment-requests";
import { getBrowserSupabase, portalError, TESTNET_EXPLORER } from "@/lib/supabase-browser";

// A payment that reached the business for a code that was cancelled or had
// expired. It is in the business's account but matches no open request.
type UnmatchedPayment = {
  id: string;
  amount: number;
  from_address: string;
  reason: "cancelled" | "expired";
  received_at: string;
  tx_hash: string;
  payment_requests: { reference: string } | null;
};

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

const STATUS_STYLE: Record<ShownStatus, string> = {
  open: "bg-amber-tint text-amber-ink",
  paid: "bg-success/10 text-success",
  cancelled: "bg-slate-100 text-slate-600",
  expired: "bg-slate-100 text-slate-600",
};

const FILTERS = [
  ["all", "All"],
  ["paid", "Paid"],
  ["open", "Waiting"],
] as const;
type Filter = (typeof FILTERS)[number][0];

export default function PaymentRequests({
  business,
  onStatements,
}: {
  business: PortalBusiness;
  onStatements: () => void;
}) {
  const supabase = getBrowserSupabase();
  const [requests, setRequests] = useState<PaymentRequest[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [activeId, setActiveId] = useState<string | null>(null);
  const [filter, setFilter] = useState<Filter>("all");
  const [unmatched, setUnmatched] = useState<UnmatchedPayment[]>([]);

  const load = useCallback(async () => {
    const { data } = await supabase
      .from("payment_requests")
      .select(COLUMNS)
      .order("created_at", { ascending: false })
      .limit(50);
    if (data) setRequests(data as PaymentRequest[]);
    const { data: stray } = await supabase
      .from("unmatched_payments")
      .select("id, amount, from_address, reason, received_at, tx_hash, payment_requests(reference)")
      .is("refunded_at", null)
      .order("received_at", { ascending: false });
    if (stray) setUnmatched(stray as unknown as UnmatchedPayment[]);
    setLoaded(true);
  }, [supabase]);

  useEffect(() => {
    Promise.resolve().then(load);
  }, [load]);

  const active = requests.find((r) => r.id === activeId) ?? null;

  // While a request is open on screen, ask KwanPay every few seconds to look
  // on Stellar for a payment with this request's memo, from any Stellar
  // wallet, then reload. The status only changes after KwanPay has verified
  // the payment on Stellar.
  const activeReference = active && shownStatus(active) === "open" ? active.reference : null;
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

  // Expired on screen but still open on the server: a payment made just
  // before expiry may not have been noticed yet (the server accepts payments
  // made in time), so look once more when such a request is shown. For a
  // cancelled or expired code this also finds money sent anyway, which the
  // server records as unmatched.
  const lateCheckReference =
    active && active.status !== "paid" && shownStatus(active) !== "open" ? active.reference : null;
  useEffect(() => {
    if (!lateCheckReference) return;
    let cancelled = false;
    (async () => {
      try {
        await supabase.functions.invoke("dfns-wallet", {
          body: { action: "check-request", reference: lateCheckReference },
        });
      } catch {
        // Nothing more to do; the request stays expired.
      }
      if (!cancelled) await load();
    })();
    return () => {
      cancelled = true;
    };
  }, [lateCheckReference, load, supabase]);

  const today = summarizeToday(requests);
  const visible = requests.filter((r) => filter === "all" || shownStatus(r) === filter);

  return (
    <div className="space-y-6">
      {/* Today at a glance */}
      <section aria-label="Today" className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <Stat label="Received today" value={formatUsdc(today.received)} highlight className="col-span-2 sm:col-span-1" />
        <Stat label="Payments today" value={String(today.paidCount)} />
        <Stat label="Waiting to be paid" value={String(today.waiting)} />
      </section>

      {unmatched.length > 0 && (
        <section
          role="status"
          className="rounded-sheet border border-amber/40 bg-amber-tint p-5 text-sm text-ink"
        >
          <h2 className="font-bold">
            {unmatched.length === 1
              ? "A payment arrived for a code that was no longer open"
              : `${unmatched.length} payments arrived for codes that were no longer open`}
          </h2>
          <ul className="mt-2 space-y-1">
            {unmatched.map((payment) => (
              <li key={payment.id}>
                {formatUsdc(Number(payment.amount))} for{" "}
                <span className="font-mono">{payment.payment_requests?.reference ?? "a code"}</span>, after it{" "}
                {payment.reason === "cancelled" ? "was cancelled" : "expired"} ·{" "}
                <a
                  className="font-semibold text-amber-ink underline"
                  href={`${TESTNET_EXPLORER}/tx/${payment.tx_hash}`}
                  target="_blank"
                  rel="noreferrer"
                >
                  Payment record
                </a>
              </li>
            ))}
          </ul>
          <p className="mt-2 text-muted">
            The money is in your KwanPay account. It doesn&apos;t count as paid for any code.{" "}
            <a className="font-semibold text-amber-ink underline" href="/contact?topic=business">
              Contact us
            </a>{" "}
            and we&apos;ll help you return it to the sender.
          </p>
        </section>
      )}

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

      {/* Payment history */}
      <section className="rounded-sheet border border-line bg-white p-6 shadow-card">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex flex-wrap items-center gap-x-4 gap-y-1">
            <h2 className="text-lg font-bold text-ink">Payment history</h2>
            <button
              onClick={onStatements}
              className="inline-flex items-center gap-1.5 py-1.5 text-sm font-semibold text-amber-ink underline"
            >
              <FileSpreadsheet size={15} aria-hidden /> Monthly statements
            </button>
          </div>
          <div role="tablist" aria-label="Filter payments" className="flex gap-1 rounded-full bg-paper p-1">
            {FILTERS.map(([key, label]) => (
              <button
                key={key}
                role="tab"
                aria-selected={filter === key}
                onClick={() => setFilter(key)}
                className={`rounded-full px-3.5 py-1.5 text-sm font-semibold transition-colors ${
                  filter === key ? "bg-white text-ink shadow-card" : "text-muted hover:text-ink"
                }`}
              >
                {label}
              </button>
            ))}
          </div>
        </div>

        {!loaded ? (
          <p className="mt-6 flex items-center gap-2 text-sm text-muted">
            <Loader2 size={14} className="animate-spin" aria-hidden /> Loading your payments
          </p>
        ) : visible.length === 0 ? (
          <div className="mt-6 flex flex-col items-center rounded-card bg-paper px-6 py-10 text-center">
            <Inbox size={28} className="text-muted" aria-hidden />
            <p className="mt-3 font-semibold text-ink">
              {requests.length === 0 ? "No payments yet" : "Nothing here"}
            </p>
            <p className="mt-1 text-sm text-muted">
              {requests.length === 0
                ? "Ask for your first payment above. It will show up here."
                : "No payments match this filter."}
            </p>
          </div>
        ) : (
          <ul className="mt-4 divide-y divide-line">
            {visible.map((r) => {
              const status = shownStatus(r);
              return (
                <li key={r.id}>
                  <button
                    onClick={() => setActiveId(r.id)}
                    className="flex w-full flex-wrap items-center justify-between gap-3 py-3.5 text-left hover:bg-paper/60"
                  >
                    <span className="min-w-0">
                      <span className="block font-semibold tabular-nums text-ink">
                        {formatUsdc(r.amount)}
                        {r.booking_reference ? (
                          <span className="font-normal text-muted"> · {r.booking_reference}</span>
                        ) : null}
                      </span>
                      <span className="block truncate text-sm text-charcoal/70">
                        {r.description ?? "Payment request"} ·{" "}
                        {new Date(r.created_at).toLocaleString("en-GB", { dateStyle: "medium", timeStyle: "short" })}
                      </span>
                    </span>
                    <span className={`rounded-full px-3 py-1 text-xs font-bold ${STATUS_STYLE[status]}`}>
                      {STATUS_LABEL[status]}
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
        )}
      </section>

      {/* Where the money goes */}
      <details className="group rounded-card border border-line bg-white px-6 py-4 text-sm text-charcoal/80 shadow-card">
        <summary className="-my-4 cursor-pointer list-none py-4 font-semibold text-ink [&::-webkit-details-marker]:hidden">
          Where do payments go?
        </summary>
        <div className="mt-3 space-y-2 leading-6">
          <p>
            Payments go straight to your KwanPay business account, and your balance is shown in US
            dollars. Payouts to Mobile Money and bank accounts are coming soon.
          </p>
          <p>
            You&apos;re in test mode: payments use test money with no real value.{" "}
            <a
              href={`${TESTNET_EXPLORER}/account/${business.stellar_receiving_key}`}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-1 font-semibold text-ink underline"
            >
              View account activity <ExternalLink size={13} aria-hidden />
            </a>
          </p>
        </div>
      </details>
    </div>
  );
}

function Stat({
  label,
  value,
  highlight = false,
  className = "",
}: {
  label: string;
  value: string;
  highlight?: boolean;
  className?: string;
}) {
  return (
    <div
      className={`rounded-card p-4 shadow-card sm:p-5 ${
        highlight ? "bg-ink-deep text-white" : "border border-line bg-white text-ink"
      } ${className}`}
    >
      <p className={`text-sm ${highlight ? "text-white/60" : "text-muted"}`}>{label}</p>
      <p className="mt-1 text-2xl font-extrabold tabular-nums tracking-tight">{value}</p>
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
    <section className="rounded-sheet border border-line bg-white p-6 shadow-card sm:p-8">
      <h2 className="text-xl font-bold text-ink">Ask for a payment</h2>
      <p className="mt-1.5 leading-7 text-charcoal/75">
        Enter the amount and show the code. The traveler scans it in the KwanPay app, and this page
        turns to Paid as soon as the payment is confirmed.
      </p>
      <form onSubmit={submit} className="mt-6 grid grid-cols-1 gap-5 sm:grid-cols-2">
        <TextInput label="Amount (USDC)" icon={DollarSign} type="number" value={amount} onChange={setAmount} required placeholder="25.00" />
        <SelectInput label="Code valid for" icon={Clock} options={EXPIRY.map(([l]) => l)} value={expiry} onChange={setExpiry} />
        <TextInput label="What it's for" icon={FileText} value={description} onChange={setDescription} optional maxLength={300} placeholder="Airport pickup, 2 people" />
        <TextInput label="Booking reference" icon={Ticket} value={booking} onChange={setBooking} optional maxLength={40} />
        {error ? (
          <p role="alert" className="rounded-control bg-red-50 px-4 py-3 text-sm font-semibold text-red-700 sm:col-span-2">
            {error}
          </p>
        ) : null}
        <div className="sm:col-span-2">
          <button
            type="submit"
            disabled={busy}
            className="inline-flex w-full items-center justify-center gap-2 rounded-full bg-amber px-6 py-3.5 text-[15px] font-semibold text-ink transition-colors hover:bg-amber-deep hover:text-white disabled:opacity-60 sm:w-auto"
          >
            {busy ? <Loader2 size={16} className="animate-spin" aria-hidden /> : null}
            {busy ? "Creating…" : "Show payment code"}
          </button>
        </div>
      </form>
    </section>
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
  const [fullScreen, setFullScreen] = useState(false);
  const status = shownStatus(request);

  useEffect(() => {
    QRCode.toDataURL(request.sep7_uri, { margin: 1, width: 640, errorCorrectionLevel: "M" })
      .then(setQr)
      .catch(() => setQr(null));
  }, [request.sep7_uri]);

  // Leave full screen once the request is no longer waiting (paid or ended).
  const showFull = fullScreen && status === "open";

  useEffect(() => {
    if (!showFull) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") setFullScreen(false);
    };
    window.addEventListener("keydown", onKey);
    // Keep the page behind still while the code fills the screen.
    const previous = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      window.removeEventListener("keydown", onKey);
      document.body.style.overflow = previous;
    };
  }, [showFull]);

  async function cancel() {
    setCancelling(true);
    await supabase.rpc("cancel_payment_request", { p_request_id: request.id });
    setCancelling(false);
    onChanged();
  }

  const validUntil = new Date(request.expires_at).toLocaleTimeString("en-GB", { timeStyle: "short" });

  return (
    <section className="rounded-sheet border border-line bg-white p-6 shadow-card md:p-10">
      <div className="flex items-start justify-between gap-4">
        <div className="min-w-0">
          <p className="text-sm font-semibold text-charcoal/70">{businessName} asks for</p>
          <p className="mt-1 text-4xl font-extrabold tabular-nums tracking-tight text-ink">{formatUsdc(request.amount)}</p>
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
        <div className="kp-pop mt-8 rounded-card bg-success/10 p-8 text-center">
          <span className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-success text-white">
            <CheckCircle2 size={34} aria-hidden />
          </span>
          <p className="mt-4 text-2xl font-extrabold text-ink">Payment received</p>
          <p className="mt-1 text-charcoal/80">
            {formatUsdc(request.amount)}
            {request.paid_at
              ? ` at ${new Date(request.paid_at).toLocaleTimeString("en-GB", { timeStyle: "short" })}`
              : ""}
          </p>
          <div className="mt-6 flex flex-wrap justify-center gap-3">
            <button
              onClick={onClose}
              className="inline-flex items-center gap-2 rounded-full bg-ink px-5 py-3 text-sm font-semibold text-white hover:bg-ink-deep"
            >
              <Plus size={16} aria-hidden /> New request
            </button>
            {request.paid_tx_hash ? (
              <a
                href={`${TESTNET_EXPLORER}/tx/${request.paid_tx_hash}`}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-2 rounded-full border border-line bg-white px-5 py-3 text-sm font-semibold text-ink hover:border-ink/40"
              >
                Payment record <ExternalLink size={14} aria-hidden />
              </a>
            ) : null}
          </div>
        </div>
      ) : status === "open" ? (
        <div className="mt-8 flex flex-col items-center gap-4 text-center">
          <QrImage src={qr} size={300} />
          <p className="flex items-center gap-2 font-medium text-charcoal">
            <Loader2 size={15} className="animate-spin text-amber-ink" aria-hidden /> Waiting for the traveler to pay
          </p>
          <p className="max-w-md text-sm text-charcoal/70">
            The traveler scans this code with the KwanPay app, or enters{" "}
            <span className="whitespace-nowrap font-mono font-semibold text-ink">{request.reference}</span> in the app.
            Valid until {validUntil}.
          </p>
          <div className="flex flex-wrap justify-center gap-3">
            <button
              onClick={() => setFullScreen(true)}
              className="inline-flex items-center gap-2 rounded-full bg-ink px-5 py-2.5 text-sm font-semibold text-white hover:bg-ink-deep"
            >
              <Maximize2 size={15} aria-hidden /> Show full screen
            </button>
            <button
              onClick={cancel}
              disabled={cancelling}
              className="rounded-full border border-line px-5 py-2.5 text-sm font-semibold text-ink hover:border-ink/40 disabled:opacity-60"
            >
              {cancelling ? "Cancelling…" : "Cancel request"}
            </button>
          </div>
        </div>
      ) : (
        <div className="mt-8 rounded-card bg-slate-50 p-6 text-center">
          <p className="text-charcoal/80">
            This request is {STATUS_LABEL[status].toLowerCase()}. Create a new one to ask for payment again.
          </p>
          <button
            onClick={onClose}
            className="mt-4 inline-flex items-center gap-2 rounded-full bg-ink px-5 py-2.5 text-sm font-semibold text-white hover:bg-ink-deep"
          >
            <Plus size={15} aria-hidden /> New request
          </button>
        </div>
      )}

      {/* Full screen, for showing the code at a counter or across a table. */}
      {showFull ? (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Payment code, full screen"
          className="fixed inset-0 z-[60] flex flex-col items-center justify-center gap-6 bg-white p-6 text-center"
        >
          <button
            onClick={() => setFullScreen(false)}
            aria-label="Close full screen"
            className="absolute right-4 top-4 rounded-full p-3 text-charcoal/70 hover:bg-slate-100"
          >
            <X size={24} aria-hidden />
          </button>
          <div>
            <p className="text-lg font-semibold text-charcoal/80">{businessName}</p>
            <p className="text-5xl font-extrabold tabular-nums tracking-tight text-ink">{formatUsdc(request.amount)}</p>
            {request.description ? <p className="mt-1 text-charcoal/80">{request.description}</p> : null}
          </div>
          <QrImage src={qr} size={420} />
          <p className="flex items-center gap-2 text-lg font-medium text-charcoal">
            <Loader2 size={18} className="animate-spin text-amber-ink" aria-hidden /> Scan with the KwanPay app to pay
          </p>
        </div>
      ) : null}
    </section>
  );
}

function QrImage({ src, size }: { src: string | null; size: number }) {
  const box = { width: size, height: size, maxWidth: "min(80vw, 80vh)", maxHeight: "min(80vw, 80vh)" };
  return src ? (
    // eslint-disable-next-line @next/next/no-img-element
    <img src={src} alt="Payment code" width={size} height={size} style={box} className="rounded-card border border-line" />
  ) : (
    <div style={box} className="flex items-center justify-center rounded-card border border-line">
      <Loader2 className="animate-spin text-amber-ink" aria-hidden />
    </div>
  );
}
