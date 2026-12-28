import { csvCell } from "./csv";

/**
 * Pure helpers for monthly business statements (unit tested).
 *
 * Months and times are Ghana time, which is GMT all year, whatever the
 * device's own clock is set to. The website and the app then always give
 * the same statement for the same month.
 */

/** A month as "2026-12". */
export type Month = string;

export type PaidRequest = {
  reference: string;
  amount: number | string;
  description: string | null;
  booking_reference: string | null;
  paid_at: string;
  paid_tx_hash: string | null;
};

export type StrayPayment = {
  amount: number | string;
  reason: "cancelled" | "expired";
  received_at: string;
  refunded_at: string | null;
  tx_hash: string;
  payment_requests: { reference: string } | null;
};

export type StatementLine = {
  at: string;
  description: string;
  booking: string;
  reference: string;
  amount: number;
  record: string;
};

export type Statement = {
  month: Month;
  /** Payments made for the business's codes. These make up the total. */
  payments: StatementLine[];
  /** Money that arrived for a code that was no longer open. Kept apart. */
  strays: StatementLine[];
  total: number;
  strayTotal: number;
};

export function monthOf(when: Date | string): Month {
  return new Date(when).toISOString().slice(0, 7);
}

/** "December 2026" */
export function monthLabel(month: Month): string {
  return new Date(`${month}-01T00:00:00Z`).toLocaleDateString("en-GB", {
    month: "long",
    year: "numeric",
    timeZone: "UTC",
  });
}

/** The month's first moment, and the next month's: from <= t < to. */
export function monthRange(month: Month): { from: string; to: string } {
  const [year, m] = month.split("-").map(Number);
  return {
    from: new Date(Date.UTC(year, m - 1, 1)).toISOString(),
    to: new Date(Date.UTC(year, m, 1)).toISOString(),
  };
}

/** Every month from [since] to now, newest first. */
export function monthsSince(since: string, now = new Date()): Month[] {
  const first = monthOf(since);
  const months: Month[] = [];
  let year = now.getUTCFullYear();
  let m = now.getUTCMonth();
  do {
    months.push(monthOf(new Date(Date.UTC(year, m, 1))));
    m -= 1;
    if (m < 0) {
      m = 11;
      year -= 1;
    }
  } while (monthOf(new Date(Date.UTC(year, m, 1))) >= first);
  return months;
}

/** Adds in cents, so many small payments never drift. */
const sum = (lines: StatementLine[]) =>
  lines.reduce((cents, line) => cents + Math.round(line.amount * 100), 0) / 100;

export function buildStatement(month: Month, paid: PaidRequest[], stray: StrayPayment[]): Statement {
  const payments = paid.map((r) => ({
    at: r.paid_at,
    description: r.description?.trim() || "Payment",
    booking: r.booking_reference ?? "",
    reference: r.reference,
    amount: Number(r.amount),
    record: r.paid_tx_hash ?? "",
  }));
  const strays = stray.map((p) => ({
    at: p.received_at,
    description:
      `Paid after the code ${p.reason === "cancelled" ? "was cancelled" : "expired"}` +
      (p.refunded_at ? ", since returned" : ""),
    booking: "",
    reference: p.payment_requests?.reference ?? "",
    amount: Number(p.amount),
    record: p.tx_hash,
  }));
  return { month, payments, strays, total: sum(payments), strayTotal: sum(strays) };
}

/** "22 Dec 2026" */
export function statementDate(at: string): string {
  return new Date(at).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" });
}

/** "16:18" */
export function statementTime(at: string): string {
  return new Date(at).toISOString().slice(11, 16);
}

/** One row per payment, dates as 2026-12-22 so spreadsheets sort them. */
export function statementCsv(statement: Statement): string {
  const header = [
    "Date", "Time (GMT)", "Type", "Description", "Booking reference",
    "Amount", "Currency", "Payment code", "Payment record", "Money",
  ];
  const row = (type: string) => (line: StatementLine) => [
    new Date(line.at).toISOString().slice(0, 10),
    statementTime(line.at),
    type,
    line.description,
    line.booking,
    line.amount.toFixed(2),
    "USDC",
    line.reference,
    line.record,
    "Test money",
  ];
  return [
    header,
    ...statement.payments.map(row("Payment")),
    ...statement.strays.map(row("Code no longer open")),
  ].map((cells) => cells.map(csvCell).join(",")).join("\r\n") + "\r\n";
}

/** "KwanPay-statement-Enonos-Eatery-2026-12" */
export function statementFileName(business: string, month: Month): string {
  const name = business
    .normalize("NFD")
    .replace(/[\u0300-\u036f'’]/g, "")
    .replace(/[^A-Za-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
  return ["KwanPay-statement", name, month].filter(Boolean).join("-");
}
