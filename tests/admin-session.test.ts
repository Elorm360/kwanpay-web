import { describe, expect, it } from "vitest";

import {
  ADMIN_SESSION_MAX_AGE_SECONDS,
  createAdminSessionToken,
  sessionStillValid,
  verifyAdminSessionToken,
} from "../lib/admin-session";

const SECRET = "test-secret-that-is-long-enough-for-session-signing";
const NOW = 1_700_000_000_000;
const ADMIN = {
  adminId: "241e68ce-9973-4a29-90c2-86bca1665747",
  email: "owner@kwanpay.com",
  displayName: "KwanPay Owner",
  role: "owner" as const,
  twoStep: true as const,
};

describe("admin session tokens", () => {
  it("accepts a valid signed token", async () => {
    const token = await createAdminSessionToken(SECRET, ADMIN, NOW);

    const session = await verifyAdminSessionToken(token, SECRET, NOW + 1_000);
    expect(session).toMatchObject(ADMIN);
  });

  it("rejects tampered and wrongly signed tokens", async () => {
    const token = await createAdminSessionToken(SECRET, ADMIN, NOW);

    await expect(
      verifyAdminSessionToken(`${token}tampered`, SECRET, NOW)
    ).resolves.toBeNull();
    await expect(
      verifyAdminSessionToken(token, "different-secret", NOW)
    ).resolves.toBeNull();
  });

  it("rejects sessions that skipped the second step", async () => {
    const { twoStep, ...passwordOnly } = ADMIN;
    expect(twoStep).toBe(true);
    const token = await createAdminSessionToken(SECRET, passwordOnly as typeof ADMIN, NOW);
    await expect(verifyAdminSessionToken(token, SECRET, NOW)).resolves.toBeNull();
  });

  it("rejects expired tokens", async () => {
    const token = await createAdminSessionToken(SECRET, ADMIN, NOW);
    const afterExpiry =
      NOW + ADMIN_SESSION_MAX_AGE_SECONDS * 1000 + 1;

    await expect(
      verifyAdminSessionToken(token, SECRET, afterExpiry)
    ).resolves.toBeNull();
  });
});

describe("admin session revocation", () => {
  it("keeps sessions when nothing was revoked", async () => {
    const token = await createAdminSessionToken(SECRET, ADMIN, NOW);
    const session = (await verifyAdminSessionToken(token, SECRET, NOW))!;
    expect(sessionStillValid(session, null)).toBe(true);
    expect(sessionStillValid(session, "-infinity")).toBe(true);
  });

  it("rejects sessions issued before sign-out, keeps later ones", async () => {
    const before = (await verifyAdminSessionToken(
      await createAdminSessionToken(SECRET, ADMIN, NOW),
      SECRET,
      NOW
    ))!;
    const revokedAt = new Date(NOW + 60_000).toISOString();
    const after = (await verifyAdminSessionToken(
      await createAdminSessionToken(SECRET, ADMIN, NOW + 120_000),
      SECRET,
      NOW + 120_000
    ))!;
    expect(before.issuedAt).toBe(NOW);
    expect(sessionStillValid(before, revokedAt)).toBe(false);
    expect(sessionStillValid(after, revokedAt)).toBe(true);
  });

  it("works out issue time for older tokens from their expiry", () => {
    const legacy = {
      ...ADMIN,
      expiresAt: NOW + ADMIN_SESSION_MAX_AGE_SECONDS * 1000,
    };
    expect(sessionStillValid(legacy, new Date(NOW + 1).toISOString())).toBe(false);
    expect(sessionStillValid(legacy, new Date(NOW - 1).toISOString())).toBe(true);
  });
});
