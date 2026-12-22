import { describe, expect, it } from "vitest";

import { ledgerAlert, signedAmount, walletHoldSchema, walletMoney, walletSearchSchema } from "../lib/wallet-admin";

const now = new Date("2026-12-23T12:00:00Z");

describe("ledgerAlert", () => {
  it("is quiet when last night's check found nothing", () => {
    expect(ledgerAlert({ checked_at: "2026-12-23T02:30:00Z", problem_count: 0 }, now)).toBeNull();
  });
  it("warns about problems, however old the check is", () => {
    expect(ledgerAlert({ checked_at: "2026-12-23T02:30:00Z", problem_count: 1 }, now)?.message).toContain("1 problem found");
    expect(ledgerAlert({ checked_at: "2026-12-01T02:30:00Z", problem_count: 3 }, now)?.tone).toBe("problem");
  });
  it("warns when the check has stopped, or never ran", () => {
    expect(ledgerAlert({ checked_at: "2026-12-21T02:30:00Z", problem_count: 0 }, now)?.tone).toBe("overdue");
    expect(ledgerAlert(null, now)?.tone).toBe("overdue");
  });
});

describe("money", () => {
  it("shows digital dollars as USD, and money out with a minus", () => {
    expect(walletMoney(1234.5, "USDC")).toBe("USD 1,234.50");
    expect(walletMoney(signedAmount({ type: "Payment", amount: 9.8 }), "USDC")).toBe("- USD 9.80");
    expect(walletMoney(signedAmount({ type: "Receive", amount: 7 }), "GHS")).toBe("GHS 7.00");
  });
});

describe("requests", () => {
  it("needs a real reason for a hold", () => {
    expect(walletHoldSchema.safeParse({ hold: true, reason: "   no   " }).success).toBe(false);
    expect(walletHoldSchema.safeParse({ hold: true, reason: "Stolen phone" }).success).toBe(true);
    expect(walletHoldSchema.safeParse({ reason: "Stolen phone" }).success).toBe(false);
    expect(walletHoldSchema.safeParse({ hold: true, reason: "x".repeat(501) }).success).toBe(false);
  });
  it("trims searches and limits their length", () => {
    expect(walletSearchSchema.parse({ query: " ama " }).query).toBe("ama");
    expect(walletSearchSchema.safeParse({ query: "x".repeat(201) }).success).toBe(false);
  });
});
