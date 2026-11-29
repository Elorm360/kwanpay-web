import "server-only";

import {
  clearLoginFailures,
  getLoginRateLimit,
  recordFailedLogin,
} from "./login-rate-limit";
import { createRateLimiter } from "./rate-limit";
import { getSupabaseAdmin } from "./supabaseAdmin";

/**
 * Rate limits kept in the database, so every server instance shares one
 * count (in-memory limits reset per serverless instance). If the database
 * can't be reached, falls back to the in-memory limiter for that instance
 * rather than locking everyone out.
 */

export type RateResult = { limited: boolean; retryAfterSeconds: number };

type Row = { limited: boolean; retry_after_seconds: number };

function toResult(data: unknown): RateResult | null {
  const row = (Array.isArray(data) ? data[0] : data) as Row | undefined;
  if (!row || typeof row.limited !== "boolean") return null;
  return { limited: row.limited, retryAfterSeconds: row.retry_after_seconds ?? 0 };
}

const fallbacks = new Map<string, ReturnType<typeof createRateLimiter>>();

/** Counts one hit for [key]; limited once more than [limit] in the window. */
export async function hitRateLimit(
  key: string,
  limit: number,
  windowSeconds: number
): Promise<RateResult> {
  try {
    const { data, error } = await getSupabaseAdmin().rpc("rate_limit_hit", {
      p_key: key,
      p_limit: limit,
      p_window_seconds: windowSeconds,
    });
    const result = error ? null : toResult(data);
    if (result) return result;
    if (error) console.error("RATE LIMIT HIT ERROR:", error.code ?? error.message);
  } catch (error) {
    console.error("RATE LIMIT HIT ERROR:", error);
  }
  const name = `${limit}/${windowSeconds}`;
  let limiter = fallbacks.get(name);
  if (!limiter) {
    limiter = createRateLimiter({ limit, windowMs: windowSeconds * 1000 });
    fallbacks.set(name, limiter);
  }
  return limiter.hit(key);
}

// Sign-in failures: 5 per 15 minutes, per address and per account.
export const LOGIN_MAX_FAILURES = 5;
export const LOGIN_WINDOW_SECONDS = 15 * 60;

/** Whether [key] has used up its sign-in failures, without counting one. */
export async function peekLoginLimit(key: string): Promise<RateResult> {
  try {
    const { data, error } = await getSupabaseAdmin().rpc("rate_limit_peek", {
      p_key: key,
      p_limit: LOGIN_MAX_FAILURES,
    });
    const result = error ? null : toResult(data);
    if (result) return result;
  } catch {}
  return getLoginRateLimit(key);
}

export async function recordLoginFailure(key: string): Promise<void> {
  recordFailedLogin(key);
  await hitRateLimit(key, LOGIN_MAX_FAILURES, LOGIN_WINDOW_SECONDS);
}

export async function clearLoginLimit(key: string): Promise<void> {
  clearLoginFailures(key);
  try {
    await getSupabaseAdmin().rpc("rate_limit_clear", { p_key: key });
  } catch {}
}
