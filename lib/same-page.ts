/**
 * If [href] points at the page already open ([pathname]), returns what to
 * scroll to: a section id, or null hash for the top of the page. Returns
 * null for links to other pages, other sites, mail and phone links.
 */
export function samePageTarget(
  href: string,
  pathname: string
): { hash: string | null } | null {
  if (!href || /^[a-z][a-z0-9+.-]*:/i.test(href) || href.startsWith("//")) return null;

  const hashIndex = href.indexOf("#");
  const beforeHash = hashIndex === -1 ? href : href.slice(0, hashIndex);
  const hash = hashIndex === -1 ? null : decodeURIComponent(href.slice(hashIndex + 1)) || null;
  // Queries change what the page shows; let Next.js handle those.
  if (beforeHash.includes("?")) return null;

  const path = beforeHash === "" ? pathname : beforeHash;
  const normalise = (value: string) => (value.length > 1 ? value.replace(/\/+$/, "") : value);
  if (normalise(path) !== normalise(pathname)) return null;

  return { hash };
}
