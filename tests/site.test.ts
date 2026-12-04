import { describe, expect, it } from "vitest";

import { PRODUCTION_SITE_URL, retiredHostRedirect } from "../lib/site";

describe("site address", () => {
  it("is www.kwanpay.app", () => {
    expect(PRODUCTION_SITE_URL).toBe("https://www.kwanpay.app");
  });

  it("sends the old Vercel addresses to the new site, keeping the path", () => {
    expect(retiredHostRedirect(new URL("https://kwanpay.vercel.app/business/portal?x=1"))?.toString()).toBe(
      "https://www.kwanpay.app/business/portal?x=1"
    );
    expect(retiredHostRedirect(new URL("https://transvista-landing.vercel.app/"))?.toString()).toBe(
      "https://www.kwanpay.app/"
    );
  });

  it("leaves the live site and preview deployments alone", () => {
    expect(retiredHostRedirect(new URL("https://www.kwanpay.app/contact"))).toBeNull();
    expect(retiredHostRedirect(new URL("https://kwanpay-git-feature-x.vercel.app/"))).toBeNull();
    expect(retiredHostRedirect(new URL("http://localhost:3000/"))).toBeNull();
  });
});
