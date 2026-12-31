import { describe, expect, it } from "vitest";

import { GET } from "@/app/.well-known/assetlinks.json/route";
import { cedis, parseTripCode, tripDay, tripPayments, usdc, whyNotPayable, type PublicTrip } from "@/lib/trip";

const trip: PublicTrip = {
  code: "ABCDEFGH23",
  title: "Cape Coast day trip",
  note: null,
  starts_on: "2027-01-05",
  items: [{ kind: "tour", title: "Castle tour", amount: 100.5 }],
  total: 100.5,
  deposit: 30.15,
  payments: [],
  due_part: "deposit",
  due_amount: 30.15,
  cancelled: false,
  business_name: "Coast Tours",
  business_city: "Cape Coast",
  business_active: true,
};
const paid = (part: "deposit" | "balance") => ({ part, amount: 1, paid_at: "2026-12-31T10:00:00Z" });

describe("trip page", () => {
  it("accepts only real codes", () => {
    expect(parseTripCode("abcdefgh23")).toBe("ABCDEFGH23");
    for (const bad of ["ABCDEFGH2", "ABCDEFGH01", "ABCDEFGHI2", "../secret", ""]) expect(parseTripCode(bad)).toBeNull();
  });

  it("shows the deposit, then the balance", () => {
    expect(tripPayments(trip)).toEqual([
      { label: "Deposit", amount: 30.15, state: "Due now" },
      { label: "Balance", amount: 70.35, state: "After the deposit" },
    ]);
    const booked = { ...trip, payments: [paid("deposit")], due_part: "balance" as const };
    expect(tripPayments(booked).map((p) => p.state)).toEqual(["Paid", "Due now"]);
    expect(tripPayments({ ...trip, deposit: 0, due_part: "full" })).toEqual([
      { label: "Payment", amount: 100.5, state: "Due now" },
    ]);
  });

  it("offers to pay only when it can be paid", () => {
    expect(whyNotPayable(trip)).toBeNull();
    expect(whyNotPayable({ ...trip, due_part: null })).toMatch("Paid in full");
    expect(whyNotPayable({ ...trip, business_active: false })).toMatch("not taking payments");
    expect(whyNotPayable({ ...trip, cancelled: true, due_part: null })).toBe("Coast Tours cancelled this trip.");
    expect(whyNotPayable({ ...trip, cancelled: true, due_part: null, payments: [paid("deposit")] })).toMatch("return");
  });

  it("writes money and dates plainly", () => {
    expect(usdc(1234.5)).toBe("1,234.50 USDC");
    expect(cedis(100.5, 12)).toBe("≈ GH₵ 1,206");
    expect(cedis(100.5, null)).toBeNull();
    expect(tripDay("2027-01-05")).toBe("5 January 2027");
  });

  it("names the Android app that may open trip links", async () => {
    const [entry] = await GET().json();
    expect(entry.target.package_name).toBe("app.kwanpay");
    expect(entry.target.sha256_cert_fingerprints[0]).toMatch(/^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);
  });
});
