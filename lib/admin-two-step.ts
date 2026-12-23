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

export type SecondStep =
  /** Signed in. A recovery code comes with it when one was just made. */
  | { step: "done"; recoveryCode: string | null }
  | { step: "code" }
  /** `uri` goes in a QR code; `secret` is for typing in by hand. */
  | { step: "setup"; uri: string; secret: string }
  | { step: "wrong" };

function must<T>(result: { data: T; error: unknown }): NonNullable<T> {
  if (result.error || !result.data) throw result.error ?? new Error("No data");
  return result.data;
}

/** Starts again from a new secret, dropping any setup left half done. */
async function startSetup(client: SupabaseClient): Promise<SecondStep> {
  const { all } = must(await client.auth.mfa.listFactors());
  for (const factor of all.filter((f) => f.status !== "verified")) {
    must(await client.auth.mfa.unenroll({ factorId: factor.id }));
  }
  const { totp } = must(
    await client.auth.mfa.enroll({ factorType: "totp", issuer: "KwanPay Admin", friendlyName: "Authenticator" }),
  );
  return { step: "setup", uri: totp.uri, secret: totp.secret };
}

/**
 * What stands between a correct password and the admin area. `client` is
 * signed in as the admin with that password; `service` is the server's own.
 * Throws when the service fails, which must never count as signed in.
 */
export async function secondStep(
  client: SupabaseClient,
  service: SupabaseClient,
  adminId: string,
  input: { code?: string; recoveryCode?: string },
): Promise<SecondStep> {
  if (input.recoveryCode) {
    const hash = hashRecoveryCode(input.recoveryCode);
    if (!hash) return { step: "wrong" };
    const used = await service.rpc("admin_use_recovery_code", { p_admin_id: adminId, p_code_hash: hash });
    if (used.error) throw used.error;
    return used.data === true ? startSetup(client) : { step: "wrong" };
  }

  const { all } = must(await client.auth.mfa.listFactors());
  const totp = all.filter((f) => f.factor_type === "totp");
  const verified = totp.find((f) => f.status === "verified");
  if (!input.code) return verified ? { step: "code" } : startSetup(client);

  // With none verified yet, the right code finishes setting up.
  const factor = verified ?? totp[0];
  if (!factor) return startSetup(client);
  const { error } = await client.auth.mfa.challengeAndVerify({ factorId: factor.id, code: input.code });
  if (error) {
    if (error.code === "mfa_verification_failed") return { step: "wrong" };
    throw error;
  }

  // Made at first setup, and again if saving it ever failed.
  const saved = must(
    await service.from("admin_users").select("recovery_code_hash").eq("id", adminId).single(),
  );
  if (saved.recovery_code_hash) return { step: "done", recoveryCode: null };
  const recoveryCode = newRecoveryCode();
  const { error: saveError } = await service
    .from("admin_users")
    .update({ recovery_code_hash: hashRecoveryCode(recoveryCode) })
    .eq("id", adminId);
  if (saveError) throw saveError;
  return { step: "done", recoveryCode };
}
