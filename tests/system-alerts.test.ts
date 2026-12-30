import { describe, expect, it } from "vitest";

import { alertBanner, alertRecipientSchema, checksStopped, isHealthy, isQuiet } from "../lib/system-alerts";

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

describe("running out of new wallets", () => {
  it("is neither an outage nor a break-in", () => {
    for (const kind of ["wallets_low", "wallets_full", "wallets_today"]) {
      expect(isHealthy([{ kind }], fresh, now)).toBe(true);
      expect(isQuiet([{ kind }])).toBe(true);
    }
  });
});

describe("isQuiet", () => {
  it("notices threats, which never make KwanPay look down", () => {
    expect(isQuiet([])).toBe(true);
    expect(isQuiet([{ kind: "wallet_service" }])).toBe(true);
    for (const kind of ["probing", "blocked_account", "password_guessing", "admin_guessing", "sign_up_jump"]) {
      expect(isQuiet([{ kind }])).toBe(false);
      expect(isHealthy([{ kind }], fresh, now)).toBe(true);
    }
  });
});

describe("alertRecipientSchema", () => {
  it("needs an email and a choice", () => {
    expect(alertRecipientSchema.parse({ email: " a@example.com ", on: true }).email).toBe("a@example.com");
    expect(alertRecipientSchema.safeParse({ email: "nope", on: true }).success).toBe(false);
    expect(alertRecipientSchema.safeParse({ email: "a@example.com" }).success).toBe(false);
  });
});
