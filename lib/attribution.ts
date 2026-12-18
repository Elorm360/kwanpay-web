import { z } from "zod";

/**
 * Where a visitor came from: the utm_* tags on the link they followed (we
 * put these on every social post) and, failing that, the site that linked
 * to us. Saved with an early-access sign-up so we can see which platform and
 * which post brought each person.
 */

const tag = z
  .string()
  .trim()
  .toLowerCase()
  .max(100)
  .regex(/^[a-z0-9._~\-+ ]+$/);

export const attributionSchema = z.object({
  utm_source: tag.optional(),
  utm_medium: tag.optional(),
  utm_campaign: tag.optional(),
  utm_content: tag.optional(),
  referrer_host: tag.optional(),
});

export type Attribution = z.infer<typeof attributionSchema>;

const UTM_KEYS = ["utm_source", "utm_medium", "utm_campaign", "utm_content"] as const;

const STORAGE_KEY = "kp_attribution";

/**
 * Reads the tags from a page's query string and referrer. Keeps only values
 * that pass the schema, drops links from our own site, and returns null when
 * there is nothing to keep.
 */
export function parseAttribution(
  search: string,
  referrer: string,
  ownHost: string
): Attribution | null {
  const params = new URLSearchParams(search);
  const raw: Record<string, string> = {};

  for (const key of UTM_KEYS) {
    const value = params.get(key);
    if (value) raw[key] = value;
  }

  const referrerHost = hostOf(referrer);
  if (referrerHost && !sameSite(referrerHost, ownHost)) {
    raw.referrer_host = referrerHost;
  }

  const kept: Attribution = {};
  for (const [key, value] of Object.entries(raw)) {
    const parsed = tag.safeParse(value);
    if (parsed.success && parsed.data) kept[key as keyof Attribution] = parsed.data;
  }

  return Object.keys(kept).length > 0 ? kept : null;
}

function hostOf(url: string) {
  if (!url) return null;
  try {
    return new URL(url).hostname.toLowerCase();
  } catch {
    return null;
  }
}

/** kwanpay.app and www.kwanpay.app count as the same site. */
function sameSite(a: string, b: string) {
  const bare = (host: string) => host.toLowerCase().replace(/^www\./, "");
  return bare(a) === bare(b);
}

/**
 * Remembers the first tagged visit of this browser tab, so a visitor who
 * lands on the homepage from a post and then opens the early-access page is
 * still credited to that post. Browser only.
 */
export function rememberAttribution() {
  const found = parseAttribution(
    window.location.search,
    document.referrer,
    window.location.hostname
  );
  if (!found) return;
  try {
    if (!window.sessionStorage.getItem(STORAGE_KEY)) {
      window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify(found));
    }
  } catch {
    // Storage can be blocked (private mode, strict settings): skip it.
  }
}

/** The tags for this visit: the current page's, else the remembered ones. Browser only. */
export function currentAttribution(): Attribution | undefined {
  const here = parseAttribution(
    window.location.search,
    document.referrer,
    window.location.hostname
  );
  if (here) return here;
  try {
    const stored = window.sessionStorage.getItem(STORAGE_KEY);
    if (!stored) return undefined;
    const parsed = attributionSchema.safeParse(JSON.parse(stored));
    return parsed.success ? parsed.data : undefined;
  } catch {
    return undefined;
  }
}
