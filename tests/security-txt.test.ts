import { expect, it } from "vitest";

import { securityTxt } from "@/lib/security-txt";

it("has what the standard asks for, and an end date less than a year away", () => {
  const now = new Date("2026-12-30T00:00:00Z");
  const text = securityTxt(now);
  expect(text).toMatch(/^Contact: mailto:contact@kwanpay\.app$/m);
  expect(text).toMatch(/^Policy: https:\/\/www\.kwanpay\.app\/security$/m);
  const expires = new Date(/^Expires: (.+)$/m.exec(text)![1]);
  expect(expires.getTime()).toBeGreaterThan(now.getTime());
  expect(expires.getTime() - now.getTime()).toBeLessThan(365 * 24 * 60 * 60 * 1000);
});
