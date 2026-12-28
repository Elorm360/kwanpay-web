/**
 * The tag and amount in a personal KwanPay link, or null if it isn't one.
 * Same rules as cleanTag and parseAmount in the app's destination.dart.
 */
export function parsePersonLink(tag: string, amount?: string | string[]) {
  const clean = tag.toLowerCase();
  if (!/^[a-z][a-z0-9_]{2,19}$/.test(clean) || clean.includes("__") || clean.endsWith("_")) return null;
  const value =
    typeof amount === "string" && /^\d{1,7}(\.\d{1,2})?$/.test(amount) && Number(amount) > 0
      ? Number(amount).toFixed(2)
      : null;
  return { tag: clean, amount: value };
}
