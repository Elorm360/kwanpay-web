import { beforeEach, describe, expect, it, vi } from "vitest";

import { hashRecoveryCode, newRecoveryCode, secondStep } from "../lib/admin-two-step";
import { verifyAdminSessionToken } from "../lib/admin-session";

type Factor = { id: string; factor_type: string; status: string };

const fake = vi.hoisted(() => ({
  factors: [] as { id: string; factor_type: string; status: string }[],
  hash: null as string | null,
  byEmail: false,
  emails: 0,
  emailUser: "a1",
  maySend: true,
  passwordOk: true,
  limited: false,
  serviceDown: false,
  signedOut: 0,
  cookies: new Map<string, string>(),
  cleared: [] as string[],
}));

const ADMIN = { id: "a1", email: "boss@example.com", display_name: "Boss", role: "owner", is_active: true };

/** Behaves like Supabase Auth: 123456 is always the right code. */
const client = {
  auth: {
    signInWithPassword: async () =>
      fake.passwordOk
        ? { data: { user: { id: ADMIN.id } }, error: null }
        : { data: { user: null }, error: { message: "no" } },
    signInWithOtp: async () => {
      fake.emails++;
      return { error: null };
    },
    verifyOtp: async ({ token }: { token: string }) =>
      token === "654321"
        ? { data: { user: { id: fake.emailUser } }, error: null }
        : { data: { user: null }, error: { code: "otp_expired" } },
    signOut: async () => void fake.signedOut++,
    mfa: {
      listFactors: async () =>
        fake.serviceDown ? { data: null, error: new Error("down") } : { data: { all: [...fake.factors] }, error: null },
      unenroll: async ({ factorId }: { factorId: string }) => {
        fake.factors = fake.factors.filter((f) => f.id !== factorId);
        return { data: { id: factorId }, error: null };
      },
      enroll: async () => {
        fake.factors.push({ id: `f${fake.factors.length}-new`, factor_type: "totp", status: "unverified" });
        return { data: { totp: { uri: "otpauth://x", secret: "SECRET" } }, error: null };
      },
      challengeAndVerify: async ({ factorId, code }: { factorId: string; code: string }) => {
        if (code !== "123456") return { data: null, error: { code: "mfa_verification_failed" } };
        fake.factors.find((f) => f.id === factorId)!.status = "verified";
        return { data: {}, error: null };
      },
    },
  },
};

const service = {
  rpc: async (_: string, args: { p_code_hash: string }) => {
    const right = fake.hash !== null && fake.hash === args.p_code_hash;
    if (right) {
      fake.hash = null;
      fake.factors = [];
      fake.byEmail = false;
    }
    return { data: right, error: null };
  },
  from: () => ({
    select: () => ({
      eq: () => ({
        single: async () => ({ data: { recovery_code_hash: fake.hash, two_step_email: fake.byEmail }, error: null }),
        maybeSingle: async () => ({ data: ADMIN, error: null }),
      }),
    }),
    update: (values: { recovery_code_hash?: string; two_step_email?: boolean }) => ({
      eq: async () => {
        if (values.recovery_code_hash) fake.hash = values.recovery_code_hash;
        if (values.two_step_email) fake.byEmail = true;
        return { error: null };
      },
    }),
  }),
};

vi.mock("server-only", () => ({}));
vi.mock("next/headers", () => ({
  cookies: async () => ({ set: (name: string, value: string) => fake.cookies.set(name, value) }),
}));
vi.mock("@/lib/supabase", () => ({ getSupabase: () => client }));
vi.mock("@/lib/supabaseAdmin", () => ({ getSupabaseAdmin: () => service }));
vi.mock("@/lib/shared-rate-limit", () => ({
  LOGIN_MAX_FAILURES: 5,
  LOGIN_WINDOW_SECONDS: 900,
  peekLoginLimit: async () => ({ limited: false, retryAfterSeconds: 0 }),
  hitRateLimit: async () => ({ limited: fake.limited, retryAfterSeconds: 60 }),
  recordLoginFailure: async () => undefined,
  clearLoginLimit: async (key: string) => void fake.cleared.push(key),
}));

const SECRET = "test-secret-that-is-long-enough-for-session-signing";
const verified: Factor = { id: "f0", factor_type: "totp", status: "verified" };
const step = (input: Parameters<typeof secondStep>[3] = {}) =>
  secondStep(client as never, service as never, ADMIN, input, async () => fake.maySend);

beforeEach(() => {
  Object.assign(fake, {
    factors: [], hash: null, byEmail: false, emails: 0, emailUser: "a1", maySend: true, passwordOk: true, limited: false, serviceDown: false, signedOut: 0,
    cookies: new Map(), cleared: [],
  });
  process.env.ADMIN_SESSION_SECRET = SECRET;
});

describe("recovery codes", () => {
  it("are readable, different, and forgiving to type", () => {
    const code = newRecoveryCode();
    expect(code).toMatch(/^([A-HJKMNP-TV-Z2-9]{5}-){3}[A-HJKMNP-TV-Z2-9]{5}$/);
    expect(newRecoveryCode()).not.toBe(code);
    expect(hashRecoveryCode(` ${code.toLowerCase().replaceAll("-", " ")} `)).toBe(hashRecoveryCode(code));
    expect(hashRecoveryCode("ABC")).toBeNull();
  });
});

describe("secondStep", () => {
  it("sets up the app, then hands over one recovery code", async () => {
    expect(await step()).toEqual({ step: "choose" });
    expect(await step({ method: "app" })).toMatchObject({ step: "setup", secret: "SECRET" });
    expect(await step({ method: "app", code: "000000" })).toEqual({ step: "wrong" });
    const done = await step({ method: "app", code: "123456" });
    expect(done).toMatchObject({ step: "done", recoveryCode: expect.any(String) });
    expect(fake.hash).toBe(hashRecoveryCode((done as { recoveryCode: string }).recoveryCode));
  });

  it("sets up codes by email the same way, and remembers", async () => {
    expect(await step({ method: "email" })).toEqual({ step: "code", via: "email" });
    expect(await step({ method: "email", code: "000000" })).toEqual({ step: "wrong" });
    expect(fake.byEmail).toBe(false);
    expect(await step({ method: "email", code: "654321" })).toMatchObject({
      step: "done",
      recoveryCode: expect.any(String),
    });
    expect(await step()).toEqual({ step: "code", via: "email" });
    expect(await step({ code: "654321" })).toEqual({ step: "done", recoveryCode: null });
    expect(fake.emails).toBe(2);
  });

  it("does not let a password alone change the method", async () => {
    fake.hash = "x";
    fake.factors = [verified];
    expect(await step({ method: "email" })).toEqual({ step: "code", via: "app" });
    expect(await step({ method: "email", code: "654321" })).toEqual({ step: "wrong" });
    expect(fake.emails).toBe(0);

    fake.factors = [];
    fake.byEmail = true;
    expect(await step({ method: "app" })).toEqual({ step: "code", via: "email" });
    expect(await step({ method: "app", code: "123456" })).toEqual({ step: "wrong" });
    expect(fake.factors).toEqual([]);
  });

  it("refuses another person's email code, and too many emails", async () => {
    fake.byEmail = true;
    fake.emailUser = "someone-else";
    expect(await step({ code: "654321" })).toEqual({ step: "wrong" });
    fake.maySend = false;
    expect(await step()).toEqual({ step: "busy" });
    expect(fake.emails).toBe(0);
  });

  it("asks for a code once set up, and never offers setup again", async () => {
    fake.factors = [verified];
    fake.hash = "x";
    expect(await step()).toEqual({ step: "code", via: "app" });
    expect(await step({ code: "123456" })).toEqual({ step: "done", recoveryCode: null });
  });

  it("clears a lost phone with the recovery code, once", async () => {
    const code = newRecoveryCode();
    fake.factors = [verified];
    fake.hash = hashRecoveryCode(code);
    expect(await step({ recoveryCode: newRecoveryCode() })).toEqual({ step: "wrong" });
    expect(fake.factors).toEqual([verified]);
    expect(await step({ recoveryCode: code })).toEqual({ step: "choose" });
    expect(await step({ recoveryCode: code })).toEqual({ step: "wrong" });
  });
});

describe("POST /api/admin/login", () => {
  async function login(extra: object = {}) {
    const { POST } = await import("../app/api/admin/login/route");
    const response = await POST(
      new Request("http://localhost/api/admin/login", {
        method: "POST",
        body: JSON.stringify({ email: ADMIN.email, password: "right", ...extra }),
      }),
    );
    return { status: response.status, body: await response.json() };
  }

  it("gives a session only after the right code", async () => {
    fake.factors = [verified];
    fake.hash = "x";
    expect((await login()).body).toEqual({ success: true, step: "code", via: "app" });
    expect((await login({ code: "000000" })).status).toBe(401);
    expect(fake.cookies.size).toBe(0);
    expect(fake.cleared).toEqual([]);

    expect((await login({ code: "123456" })).body).toMatchObject({ success: true, step: "done" });
    const session = await verifyAdminSessionToken([...fake.cookies.values()][0], SECRET);
    expect(session).toMatchObject({ adminId: ADMIN.id, twoStep: true });
    expect(fake.signedOut).toBe(3);
  });

  it("gives none during setup, recovery, a wrong password, too many tries or an outage", async () => {
    expect((await login()).body.step).toBe("choose");
    expect((await login({ method: "app" })).body.step).toBe("setup");
    expect((await login({ method: "email" })).body.step).toBe("code");

    const code = newRecoveryCode();
    fake.factors = [verified];
    fake.hash = hashRecoveryCode(code);
    expect((await login({ recoveryCode: code })).body.step).toBe("choose");

    fake.factors = [verified];
    fake.passwordOk = false;
    expect((await login({ code: "123456" })).status).toBe(401);

    fake.passwordOk = true;
    fake.limited = true;
    expect((await login({ code: "123456" })).status).toBe(429);

    fake.limited = false;
    fake.serviceDown = true;
    expect((await login({ code: "123456" })).status).toBe(503);
    expect(fake.cookies.size).toBe(0);
  });
});
