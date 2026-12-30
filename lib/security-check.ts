import "server-only";

import { createHmac, timingSafeEqual } from "node:crypto";

/**
 * The key in the address the outside security check asks. Without it, a
 * stranger could use the answer to learn whether they had been noticed.
 * Made from the admin session secret, so there is nothing extra to set up;
 * changing that secret changes the address.
 */
function checkKey(): string | null {
  const secret = process.env.ADMIN_SESSION_SECRET;
  if (!secret || secret.length < 32) return null;
  return createHmac("sha256", secret).update("kwanpay security check").digest("base64url");
}

export function securityCheckPath(): string | null {
  const key = checkKey();
  return key ? `/api/health/security?key=${key}` : null;
}

export function isSecurityCheckKey(given: string | null): boolean {
  const key = checkKey();
  if (!key || !given) return false;
  const a = Buffer.from(given);
  const b = Buffer.from(key);
  return a.length === b.length && timingSafeEqual(a, b);
}
