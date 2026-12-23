import { createHash, randomInt } from "node:crypto";

import type { SupabaseClient } from "@supabase/supabase-js";

// No I, L, O, U, 0 or 1: they are easy to misread on paper.
const ALPHABET = "ABCDEFGHJKMNPQRSTVWXYZ23456789";
const RECOVERY_LENGTH = 20;

/** About 98 bits, so a plain hash of it can't be guessed back. */
export function newRecoveryCode(): string {
  const letters = Array.from({ length: RECOVERY_LENGTH }, () => ALPHABET[randomInt(ALPHABET.length)]);
  return letters.join("").replace(/.{5}(?=.)/g, "$&-");
}

/** Null when it can't be a recovery code. Spaces, dashes and case don't matter. */
export function hashRecoveryCode(typed: string): string | null {
  const code = typed.toUpperCase().replace(/[^A-Z0-9]/g, "");
  return code.length === RECOVERY_LENGTH ? createHash("sha256").update(code).digest("hex") : null;
}

export const TWO_STEP_METHODS = ["app", "email"] as const;
export type TwoStepMethod = (typeof TWO_STEP_METHODS)[number];

export type SecondStep =
  /** Signed in. A recovery code comes with it when one was just made. */
  | { step: "done"; recoveryCode: string | null }
  /** Nothing set up yet, so the admin picks a method. */
  | { step: "choose" }
  | { step: "code"; via: TwoStepMethod }
  /** `uri` goes in a QR code; `secret` is for typing in by hand. */
  | { step: "setup"; uri: string; secret: string }
  | { step: "wrong" }
  /** Too many emails asked for. */
  | { step: "busy" };

function must<T>(result: { data: T; error: unknown }): NonNullable<T> {
  if (result.error || !result.data) throw result.error ?? new Error("No data");
  return result.data;
}

/** Starts again from a new secret, dropping any setup left half done. */
async function startAppSetup(client: SupabaseClient, unfinished: { id: string }[]): Promise<SecondStep> {
  for (const factor of unfinished) {
    must(await client.auth.mfa.unenroll({ factorId: factor.id }));
  }
  const { totp } = must(
    await client.auth.mfa.enroll({ factorType: "totp", issuer: "KwanPay Admin", friendlyName: "Authenticator" }),
  );
  return { step: "setup", uri: totp.uri, secret: totp.secret };
}

async function sendEmailCode(client: SupabaseClient, email: string): Promise<SecondStep> {
  const { error } = await client.auth.signInWithOtp({ email, options: { shouldCreateUser: false } });
  // Asked again within a minute: the code already sent still works.
  if (error && error.code !== "over_email_send_rate_limit") throw error;
  return { step: "code", via: "email" };
}

async function emailCodeIsRight(client: SupabaseClient, admin: { id: string; email: string }, code: string) {
  // The password's session ends here; checking the code starts another.
  await client.auth.signOut({ scope: "local" });
  const { data, error } = await client.auth.verifyOtp({ email: admin.email, token: code, type: "email" });
  if (error && error.code !== "otp_expired") throw error;
  return !error && data.user?.id === admin.id;
}

async function appCodeIsRight(client: SupabaseClient, factorId: string, code: string) {
  const { error } = await client.auth.mfa.challengeAndVerify({ factorId, code });
  if (error && error.code !== "mfa_verification_failed") throw error;
  return !error;
}

/**
 * What stands between a correct password and the admin area. `client` is
 * signed in as the admin with that password; `service` is the server's own.
 * `input.method` counts only while nothing is set up: a password alone must
 * never move an admin to another method. Throws when a service fails, which
 * must never count as signed in.
 */
export async function secondStep(
  client: SupabaseClient,
  service: SupabaseClient,
  admin: { id: string; email: string },
  input: { method?: TwoStepMethod; code?: string; recoveryCode?: string },
  mayEmail: () => Promise<boolean>,
): Promise<SecondStep> {
  if (input.recoveryCode) {
    const hash = hashRecoveryCode(input.recoveryCode);
    if (!hash) return { step: "wrong" };
    const used = await service.rpc("admin_use_recovery_code", { p_admin_id: admin.id, p_code_hash: hash });
    if (used.error) throw used.error;
    return used.data === true ? { step: "choose" } : { step: "wrong" };
  }

  const saved = must(
    await service.from("admin_users").select("recovery_code_hash, two_step_email").eq("id", admin.id).single(),
  );
  const apps = must(await client.auth.mfa.listFactors()).all.filter((f) => f.factor_type === "totp");
  const app = apps.find((f) => f.status === "verified");
  const method = app ? "app" : saved.two_step_email ? "email" : input.method;
  if (!method) return { step: "choose" };

  if (!input.code) {
    if (app) return { step: "code", via: "app" };
    if (method === "app") return startAppSetup(client, apps);
    return (await mayEmail()) ? sendEmailCode(client, admin.email) : { step: "busy" };
  }

  // With no app confirmed yet, the right code from the new one confirms it.
  const factor = app ?? apps[0];
  if (method === "app" && !factor) return startAppSetup(client, []);
  const right =
    method === "app"
      ? await appCodeIsRight(client, factor.id, input.code)
      : await emailCodeIsRight(client, admin, input.code);
  if (!right) return { step: "wrong" };

  // A recovery code is made at first setup, and again if saving it failed.
  const recoveryCode = saved.recovery_code_hash ? null : newRecoveryCode();
  const changes = {
    ...(recoveryCode ? { recovery_code_hash: hashRecoveryCode(recoveryCode) } : {}),
    ...(method === "email" && !saved.two_step_email ? { two_step_email: true } : {}),
  };
  if (Object.keys(changes).length) {
    const { error } = await service.from("admin_users").update(changes).eq("id", admin.id);
    if (error) throw error;
  }
  return { step: "done", recoveryCode };
}
