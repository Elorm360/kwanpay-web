import { describe, expect, it } from "vitest";

import { isCurrent } from "../lib/admin-nav";
import { buildTodos, compared, perDay, periodStart, totals } from "../lib/admin-overview";

const now = new Date("2026-12-30T15:00:00Z");
const quiet = { kyc: 0, businesses: 0, feedback: 0, alerts: 0, newLeads: 0, overdueLeads: 0 };

describe("payments each day", () => {
  it("covers every day up to today, with zeros", () => {
    const days = perDay(["2026-12-28T00:00:00Z", "2026-12-30T14:00:00Z", "2026-12-30T01:00:00Z", "2026-11-01T00:00:00Z"], 3, now);
    expect(days).toEqual([
      { day: "2026-12-28", count: 1 },
      { day: "2026-12-29", count: 0 },
      { day: "2026-12-30", count: 2 },
    ]);
  });
  it("starts the period at the first day shown", () => {
    expect(periodStart(3, now).toISOString()).toBe("2026-12-28T00:00:00.000Z");
  });
});

describe("totals", () => {
  it("keeps currencies apart, largest first", () => {
    const at = now.toISOString();
    expect(
      totals([
        { amount: 1.5, currency: "GHS", created_at: at },
        { amount: 50, currency: "USDC", created_at: at },
        { amount: 1, currency: "USDC", created_at: at },
      ]),
    ).toEqual([{ currency: "USDC", amount: 51 }, { currency: "GHS", amount: 1.5 }]);
  });
});

describe("what needs an admin", () => {
  it("is empty when nothing waits", () => {
    expect(buildTodos(quiet)).toEqual([]);
  });
  it("puts alerts first and counts in plain words", () => {
    const todos = buildTodos({ ...quiet, businesses: 1, kyc: 2, alerts: 1 });
    expect(todos.map((t) => t.title)).toEqual(["1 open alert", "2 IDs to check", "1 business to review"]);
    expect(todos.map((t) => t.urgent)).toEqual([true, false, false]);
  });
});

describe("compared", () => {
  it("says which way it moved", () => {
    expect(compared(5, 2)).toContain("3 more");
    expect(compared(2, 5)).toContain("3 fewer");
    expect(compared(2, 2)).toContain("Same");
  });
});

describe("the menu", () => {
  it("marks a wallet's own page as Wallets, not Overview", () => {
    expect(isCurrent("/admin/wallets", "/admin/wallets/1")).toBe(true);
    expect(isCurrent("/admin", "/admin/wallets/1")).toBe(false);
    expect(isCurrent("/admin", "/admin")).toBe(true);
  });
});
