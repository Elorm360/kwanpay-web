import { describe, expect, it } from "vitest";

import { alertBanner, alertRecipientSchema, checksStopped, isHealthy } from "../lib/system-alerts";

const now = new Date("2026-12-23T12:00:00Z");
const fresh = [{ checked_at: "2026-12-23T11:55:00Z" }];
const stale = [{ checked_at: "2026-12-23T11:00:00Z" }];

describe("checksStopped", () => {
  it("goes by the latest report, and counts none as stopped", () => {
    expect(checksStopped([...stale, ...fresh], now)).toBe(false);
    expect(checksStopped(stale, now)).toBe(true);
    expect(checksStopped([], now)).toBe(true);
  });
});

describe("alertBanner", () => {
  it("is quiet when all is well", () => {
    expect(alertBanner([], fresh, now)).toBeNull();
  });
  it("names one problem, and counts several", () => {
    expect(alertBanner([{ title: "The books don't agree" }], fresh, now)).toBe("The books don't agree.");
    expect(alertBanner([{ title: "The fee account is running low" }, { title: "B" }], fresh, now)).toBe(
      "2 problems need you. The latest: the fee account is running low.",
    );
  });
  it("warns when nothing is checking", () => {
    expect(alertBanner([], stale, now)).toContain("stopped checking");
  });
});

describe("isHealthy", () => {
  it("fails for KwanPay's own problems and for stopped checks", () => {
    expect(isHealthy([], fresh, now)).toBe(true);
    expect(isHealthy([{ kind: "wallet_service" }], fresh, now)).toBe(false);
    expect(isHealthy([], stale, now)).toBe(false);
  });
  it("does not email about one person's payment", () => {
    expect(isHealthy([{ kind: "payment_stuck" }], fresh, now)).toBe(true);
    expect(isHealthy([{ kind: "payment_stuck" }, { kind: "books_disagree" }], fresh, now)).toBe(false);
  });
});

describe("alertRecipientSchema", () => {
  it("needs an email and a choice", () => {
    expect(alertRecipientSchema.parse({ email: " a@example.com ", on: true }).email).toBe("a@example.com");
    expect(alertRecipientSchema.safeParse({ email: "nope", on: true }).success).toBe(false);
    expect(alertRecipientSchema.safeParse({ email: "a@example.com" }).success).toBe(false);
  });
});
