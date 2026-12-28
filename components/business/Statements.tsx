"use client";

import { useEffect, useState } from "react";
import { ArrowLeft, CalendarDays, Download, Inbox, Loader2, Printer } from "lucide-react";

import SelectInput from "@/components/forms/SelectInput";
import type { PortalBusiness } from "@/components/business/BusinessPortal";
import { formatUsdc } from "@/lib/payment-requests";
import {
  buildStatement,
  monthLabel,
  monthRange,
  monthsSince,
  statementCsv,
  statementDate,
  statementFileName,
  statementTime,
  type Month,
  type PaidRequest,
  type Statement,
  type StatementLine,
  type StrayPayment,
} from "@/lib/statements";
import { getBrowserSupabase } from "@/lib/supabase-browser";

// The database returns at most this many rows at a time.
const PAGE = 1000;

/** Reads every page, or throws: a statement must never be missing payments. */
async function readAll<T>(
  page: (from: number, to: number) => PromiseLike<{ data: unknown; error: unknown }>,
): Promise<T[]> {
  const rows: T[] = [];
  for (;;) {
    const { data, error } = await page(rows.length, rows.length + PAGE - 1);
    if (error || !Array.isArray(data)) throw new Error("Statement could not be read");
    rows.push(...(data as T[]));
    if (data.length < PAGE) return rows;
  }
}

async function loadStatement(businessId: string, month: Month): Promise<Statement> {
  const supabase = getBrowserSupabase();
  const { from, to } = monthRange(month);
  const [paid, stray] = await Promise.all([
    readAll<PaidRequest>((a, b) =>
      supabase
        .from("payment_requests")
        .select("reference, amount, description, booking_reference, paid_at, paid_tx_hash")
        .eq("business_id", businessId)
        .eq("status", "paid")
        .gte("paid_at", from)
        .lt("paid_at", to)
        .order("paid_at")
        .order("id")
        .range(a, b),
    ),
    readAll<StrayPayment>((a, b) =>
      supabase
        .from("unmatched_payments")
        .select("amount, reason, received_at, refunded_at, tx_hash, payment_requests(reference)")
        .eq("business_id", businessId)
        .gte("received_at", from)
        .lt("received_at", to)
        .order("received_at")
        .order("id")
        .range(a, b),
    ),
  ]);
  return buildStatement(month, paid, stray);
}

/** Monthly statements: totals, every payment, and files for the books. */
export default function Statements({ business, onBack }: { business: PortalBusiness; onBack: () => void }) {
  const [months] = useState(() => monthsSince(business.created_at));
  const [month, setMonth] = useState<Month>(months[0]);
  const [attempt, setAttempt] = useState(0);
  const [loaded, setLoaded] = useState<{ key: string; statement: Statement | null } | null>(null);

  // What is on screen always belongs to the chosen month: an answer for an
  // earlier choice is ignored.
  const key = `${month}#${attempt}`;
  useEffect(() => {
    let current = true;
    loadStatement(business.id, month)
      .then((statement) => current && setLoaded({ key, statement }))
      .catch(() => current && setLoaded({ key, statement: null }));
    return () => {
      current = false;
    };
  }, [business.id, month, key]);

  const loading = loaded?.key !== key;
  const statement = loading ? null : loaded.statement;
  const fileName = statementFileName(business.display_name, month);
  const empty = statement !== null && statement.payments.length + statement.strays.length === 0;

  function download() {
    if (!statement) return;
    // The mark at the start makes Excel read accents correctly.
    const url = URL.createObjectURL(new Blob(["\uFEFF", statementCsv(statement)], { type: "text/csv;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = `${fileName}.csv`;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  function print() {
    // Browsers name the saved PDF after the page title.
    const title = document.title;
    document.title = fileName;
    window.addEventListener("afterprint", () => (document.title = title), { once: true });
    window.print();
  }

  return (
    <div className="space-y-6">
      <div className="print:hidden">
        <button
          onClick={onBack}
          className="inline-flex items-center gap-2 rounded-full py-2 text-sm font-semibold text-ink hover:underline"
        >
          <ArrowLeft size={16} aria-hidden /> Back to payments
        </button>
        <div className="mt-3 flex flex-wrap items-end justify-between gap-4">
          <div className="w-full sm:w-64">
            <SelectInput
              label="Month"
              icon={CalendarDays}
              options={months.map(monthLabel)}
              value={monthLabel(month)}
              onChange={(label) => setMonth(months.find((m) => monthLabel(m) === label) ?? months[0])}
            />
          </div>
          <div className="flex w-full flex-wrap gap-3 sm:w-auto">
            <button
              onClick={download}
              disabled={!statement || empty}
              className="inline-flex flex-1 items-center justify-center gap-2 whitespace-nowrap rounded-full bg-ink px-5 py-3 text-sm font-semibold text-white hover:bg-ink-deep disabled:opacity-50 sm:flex-none"
            >
              <Download size={16} aria-hidden /> Spreadsheet
            </button>
            <button
              onClick={print}
              disabled={!statement || empty}
              className="inline-flex flex-1 items-center justify-center gap-2 whitespace-nowrap rounded-full border border-line bg-white px-5 py-3 text-sm font-semibold text-ink hover:border-ink/40 disabled:opacity-50 sm:flex-none"
            >
              <Printer size={16} aria-hidden /> Print or save PDF
            </button>
          </div>
        </div>
      </div>

      <section
        aria-busy={loading}
        className="rounded-sheet border border-line bg-white p-6 shadow-card sm:p-8 print:rounded-none print:border-0 print:p-0 print:shadow-none"
      >
        <p className="hidden text-xl font-extrabold text-ink print:block">KwanPay</p>
        <h2 className="text-xl font-bold text-ink print:mt-4">Statement for {monthLabel(month)}</h2>
        <p className="mt-1 text-sm text-muted">
          {business.display_name} · Times are Ghana time (GMT)
        </p>
        <p className="mt-3 rounded-control bg-amber-tint px-4 py-2.5 text-sm font-semibold text-amber-ink">
          Test mode: these payments used test money with no real value.
        </p>

        {loading ? (
          <p role="status" className="mt-8 flex items-center gap-2 text-sm text-muted">
            <Loader2 size={14} className="animate-spin" aria-hidden /> Loading your statement
          </p>
        ) : !statement ? (
          <div role="alert" className="mt-8">
            <p className="font-semibold text-ink">We couldn&apos;t load this statement.</p>
            <p className="mt-1 text-sm text-muted">Check your connection and try again.</p>
            <button
              onClick={() => setAttempt((n) => n + 1)}
              className="mt-4 rounded-full border border-line px-5 py-2.5 text-sm font-semibold text-ink hover:border-ink/40"
            >
              Try again
            </button>
          </div>
        ) : empty ? (
          <div className="mt-6 flex flex-col items-center rounded-card bg-paper px-6 py-10 text-center">
            <Inbox size={28} className="text-muted" aria-hidden />
            <p className="mt-3 font-semibold text-ink">No payments in {monthLabel(month)}</p>
            <p className="mt-1 text-sm text-muted">Pick another month above.</p>
          </div>
        ) : (
          <>
            <dl className="mt-6 flex flex-wrap gap-x-12 gap-y-4">
              <div>
                <dt className="text-sm text-muted">Total received</dt>
                <dd className="mt-0.5 text-3xl font-extrabold tabular-nums tracking-tight text-ink">
                  {formatUsdc(statement.total)}
                </dd>
              </div>
              <div>
                <dt className="text-sm text-muted">Payments</dt>
                <dd className="mt-0.5 text-3xl font-extrabold tabular-nums tracking-tight text-ink">
                  {statement.payments.length}
                </dd>
              </div>
            </dl>
            {statement.payments.length > 0 ? (
              <Lines caption={`Payments in ${monthLabel(month)}`} lines={statement.payments} />
            ) : null}
            {statement.strays.length > 0 ? (
              <div className="mt-8">
                <h3 className="font-bold text-ink">Paid for codes that were no longer open</h3>
                <p className="mt-1 text-sm text-muted">
                  {formatUsdc(statement.strayTotal)}, not counted in the total above.
                </p>
                <Lines caption="Payments for codes that were no longer open" lines={statement.strays} />
              </div>
            ) : null}
          </>
        )}
      </section>
    </div>
  );
}

function Lines({ caption, lines }: { caption: string; lines: StatementLine[] }) {
  return (
    <table className="mt-6 w-full text-left text-sm">
      <caption className="sr-only">{caption}</caption>
      <thead className="border-b border-line text-muted">
        <tr>
          <th scope="col" className="py-2 pr-3 font-semibold">Date</th>
          <th scope="col" className="py-2 pr-3 font-semibold">For</th>
          <th scope="col" className="py-2 text-right font-semibold">Amount</th>
        </tr>
      </thead>
      <tbody className="divide-y divide-line">
        {lines.map((line) => (
          <tr key={line.record || line.reference} className="break-inside-avoid align-top">
            <td className="whitespace-nowrap py-3 pr-3 tabular-nums text-charcoal">
              {statementDate(line.at)}
              <span className="block text-muted">{statementTime(line.at)}</span>
            </td>
            <td className="py-3 pr-3 [overflow-wrap:anywhere]">
              <span className="font-semibold text-ink">{line.description}</span>
              {line.booking ? <span className="text-charcoal/80"> · {line.booking}</span> : null}
              <span className="block font-mono text-xs text-muted">{line.reference}</span>
            </td>
            <td className="whitespace-nowrap py-3 text-right font-semibold tabular-nums text-ink">
              {formatUsdc(line.amount)}
            </td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}
