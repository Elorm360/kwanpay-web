import { describe, expect, it } from "vitest";

import {
  buildStatement,
  monthLabel,
  monthRange,
  monthsSince,
  statementCsv,
  statementDate,
  statementFileName,
  statementTime,
  type PaidRequest,
  type StrayPayment,
} from "../lib/statements";

const paid = (over: Partial<PaidRequest> = {}): PaidRequest => ({
  reference: "KWP-REQ-AAAA",
  amount: "12.50",
  description: "Lunch for two",
  booking_reference: "BOOK-1",
  paid_at: "2026-12-22T16:18:53.99+00:00",
  paid_tx_hash: "abc123",
  ...over,
});
const stray = (over: Partial<StrayPayment> = {}): StrayPayment => ({
  amount: 4,
  reason: "expired",
  received_at: "2026-12-23T09:05:00Z",
  refunded_at: null,
  tx_hash: "def456",
  payment_requests: { reference: "KWP-REQ-BBBB" },
  ...over,
});

describe("months", () => {
  it("runs from the first moment of the month to the first of the next", () => {
    expect(monthRange("2026-12")).toEqual({ from: "2026-12-01T00:00:00.000Z", to: "2027-01-01T00:00:00.000Z" });
    expect(monthRange("2028-02").to).toBe("2028-03-01T00:00:00.000Z");
  });

  it("lists every month since the business joined, newest first, across a year", () => {
    expect(monthsSince("2026-11-28T23:00:00Z", new Date("2027-01-31T23:59:00Z"))).toEqual(["2027-01", "2026-12", "2026-11"]);
  });

  it("offers the current month to a business that joined today", () => {
    expect(monthsSince("2026-12-22T10:00:00Z", new Date("2026-12-22T11:00:00Z"))).toEqual(["2026-12"]);
  });

  it("names months, dates and times in Ghana time", () => {
    expect(monthLabel("2026-12")).toBe("December 2026");
    expect(statementDate("2026-12-31T23:30:00-02:00")).toBe("1 Jan 2027");
    expect(statementTime("2026-12-22T16:18:53Z")).toBe("16:18");
  });
});

describe("buildStatement", () => {
  it("adds in cents, so small amounts never drift", () => {
    const s = buildStatement("2026-12", Array.from({ length: 1000 }, () => paid({ amount: 0.1 })), []);
    expect(s.total).toBe(100);
  });

  it("keeps money for closed codes out of the total", () => {
    const s = buildStatement("2026-12", [paid()], [stray(), stray({ reason: "cancelled", refunded_at: "2026-12-24T00:00:00Z" })]);
    expect(s.total).toBe(12.5);
    expect(s.strayTotal).toBe(8);
    expect(s.strays.map((l) => l.description)).toEqual([
      "Paid after the code expired",
      "Paid after the code was cancelled, since returned",
    ]);
  });

  it("has a plain name for a payment with no description", () => {
    expect(buildStatement("2026-12", [paid({ description: " " })], []).payments[0].description).toBe("Payment");
  });
});

describe("statementCsv", () => {
  it("writes one row per payment, marked as test money", () => {
    const rows = statementCsv(buildStatement("2026-12", [paid()], [stray()])).trimEnd().split("\r\n");
    expect(rows).toHaveLength(3);
    expect(rows[1]).toBe(
      '"2026-12-22","16:18","Payment","Lunch for two","BOOK-1","12.50","USDC","KWP-REQ-AAAA","abc123","Test money"',
    );
    expect(rows[2]).toContain('"Code no longer open"');
  });

  it("never lets a description run as a formula", () => {
    const csv = statementCsv(buildStatement("2026-12", [paid({ description: '=HYPERLINK("http://x")' })], []));
    expect(csv).toContain(`"'=HYPERLINK(""http://x"")"`);
  });
});

it("makes a safe file name", () => {
  expect(statementFileName("Enono's Eatery", "2026-12")).toBe("KwanPay-statement-Enonos-Eatery-2026-12");
  expect(statementFileName("KwanPay Demo Café", "2026-12")).toBe("KwanPay-statement-KwanPay-Demo-Cafe-2026-12");
  expect(statementFileName("旅行", "2026-12")).toBe("KwanPay-statement-2026-12");
});
