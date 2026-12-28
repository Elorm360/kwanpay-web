import { describe, expect, it } from "vitest";

import { digitalDollarBalance, signedAmount, walletHoldSchema, walletMoney, walletSearchSchema } from "../lib/wallet-admin";

describe("money", () => {
  it("shows digital dollars as USDC, and money out with a minus", () => {
    expect(walletMoney(1234.5, "USDC")).toBe("USDC 1,234.50");
    expect(walletMoney(signedAmount({ type: "Payment", amount: 9.8 }), "USDC")).toBe("- USDC 9.80");
    expect(walletMoney(signedAmount({ type: "Receive", amount: 7 }), "GHS")).toBe("GHS 7.00");
  });
});

describe("digitalDollarBalance", () => {
  const issuer = "GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5";
  it("counts only the real one, not a lookalike", () => {
    expect(digitalDollarBalance([{ asset_code: "USDC", asset_issuer: "GFAKE", balance: "999" }, { balance: "3" }])).toBe(0);
    expect(digitalDollarBalance([{ asset_code: "USDC", asset_issuer: issuer, balance: "40.2000000" }])).toBe(40.2);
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
