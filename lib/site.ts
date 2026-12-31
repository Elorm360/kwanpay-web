/** Site-wide constants shared by metadata, sitemap, structured data and UI. */

/** KwanPay's home on the web. kwanpay.app redirects here (set in Vercel). */
export const PRODUCTION_SITE_URL = "https://www.kwanpay.app";

/**
 * Hosts that used to serve the site. proxy.ts sends them to the production
 * site, keeping the path, so old links and bookmarks still work.
 */
export const RETIRED_HOSTS = ["kwanpay.vercel.app", "transvista-landing.vercel.app"];

/** Where a request to a retired host should go, or null to serve it. */
export function retiredHostRedirect(url: URL): URL | null {
  if (!RETIRED_HOSTS.includes(url.hostname)) return null;
  return new URL(url.pathname + url.search, PRODUCTION_SITE_URL);
}

function resolveSiteUrl() {
  const explicit = process.env.NEXT_PUBLIC_SITE_URL?.trim();
  if (explicit) return explicit.replace(/\/+$/, "");
  // Not VERCEL_PROJECT_PRODUCTION_URL: it named the old kwanpay.vercel.app
  // address, which then showed up as the canonical URL and in the sitemap.
  return PRODUCTION_SITE_URL;
}

export const SITE_URL = resolveSiteUrl();
/** Not a registered company yet, so never "Ltd". Add the full name once it is. */
export const SITE_NAME = "KwanPay";
export const SITE_TITLE = "KwanPay — Africa's Travel Wallet";
export const SITE_DESCRIPTION =
  "Pay for tours, stays and rides in Ghana from one wallet. KwanPay lets travelers pay tourism businesses directly and helps operators get paid faster.";
export const CONTACT_EMAIL = "contact@kwanpay.app";

/** KwanPay's official social profiles: the footer and search engines use these. */
export const SOCIAL_LINKS = {
  x: "https://x.com/kwanpay_africa",
  tiktok: "https://www.tiktok.com/@kwanpay.app",
  linkedin: "https://www.linkedin.com/company/145199238/",
} as const;
