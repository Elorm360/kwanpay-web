import { CONTACT_EMAIL, PRODUCTION_SITE_URL } from "@/lib/site";

const VALID_DAYS = 90;

export function securityTxt(now: Date): string {
  const expires = new Date(now.getTime() + VALID_DAYS * 24 * 60 * 60 * 1000);
  return [
    `Contact: mailto:${CONTACT_EMAIL}`,
    `Expires: ${expires.toISOString()}`,
    "Preferred-Languages: en",
    `Canonical: ${PRODUCTION_SITE_URL}/.well-known/security.txt`,
    `Policy: ${PRODUCTION_SITE_URL}/security`,
    "",
  ].join("\n");
}
