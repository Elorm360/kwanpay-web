import { describe, expect, it } from "vitest";

import { formatUsdc, shownStatus, STATUS_LABEL, summarizeToday } from "../lib/payment-requests";

const now = new Date(2026, 10, 29, 15, 0, 0); // 29 Nov 2026, 15:00 local
const later = new Date(now.getTime() + 60_000).toISOString();
const earlier = new Date(now.getTime() - 60_000).toISOString();
const yesterday = new Date(2026, 10, 28, 12, 0, 0).toISOString();
const thisMorning = new Date(2026, 10, 29, 9, 30, 0).toISOString();

describe("shownStatus", () => {
  it("shows an open request past its time as expired", () => {
    expect(shownStatus({ status: "open", expires_at: earlier }, now.getTime())).toBe("expired");
  });

  it("keeps an open request within its time as open", () => {
    expect(shownStatus({ status: "open", expires_at: later }, now.getTime())).toBe("open");
  });

  it("never turns paid or cancelled into expired", () => {
    expect(shownStatus({ status: "paid", expires_at: earlier }, now.getTime())).toBe("paid");
    expect(shownStatus({ status: "cancelled", expires_at: earlier }, now.getTime())).toBe("cancelled");
  });

  it("labels open requests as Waiting", () => {
    expect(STATUS_LABEL.open).toBe("Waiting");
  });
});

describe("summarizeToday", () => {
  it("adds only payments made today and counts waiting requests", () => {
    const summary = summarizeToday(
      [
        { amount: 25, status: "paid", expires_at: earlier, paid_at: thisMorning },
        { amount: 0.1, status: "paid", expires_at: earlier, paid_at: thisMorning },
        { amount: 0.2, status: "paid", expires_at: earlier, paid_at: thisMorning },
        { amount: 96, status: "paid", expires_at: earlier, paid_at: yesterday },
        { amount: 10, status: "open", expires_at: later, paid_at: null },
        { amount: 10, status: "open", expires_at: earlier, paid_at: null },
        { amount: 10, status: "cancelled", expires_at: later, paid_at: null },
      ],
      now
    );
    expect(summary).toEqual({ received: 25.3, paidCount: 3, waiting: 1 });
  });

  it("is zero with no requests", () => {
    expect(summarizeToday([], now)).toEqual({ received: 0, paidCount: 0, waiting: 0 });
  });
});

describe("formatUsdc", () => {
  it("formats with two decimals and thousands separators", () => {
    expect(formatUsdc(5)).toBe("USDC 5.00");
    expect(formatUsdc(1240.5)).toBe("USDC 1,240.50");
  });
});
