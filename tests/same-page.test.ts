import { describe, expect, it } from "vitest";

import { samePageTarget } from "../lib/same-page";

describe("samePageTarget", () => {
  it("treats a link to the current page as scroll-to-top", () => {
    expect(samePageTarget("/", "/")).toEqual({ hash: null });
    expect(samePageTarget("/business", "/business")).toEqual({ hash: null });
    expect(samePageTarget("/business/", "/business")).toEqual({ hash: null });
  });

  it("finds the section for same-page anchors", () => {
    expect(samePageTarget("/#how-it-works", "/")).toEqual({ hash: "how-it-works" });
    expect(samePageTarget("#app", "/travelers")).toEqual({ hash: "app" });
    expect(samePageTarget("/travelers#app", "/travelers")).toEqual({ hash: "app" });
  });

  it("leaves other pages to Next.js", () => {
    expect(samePageTarget("/travelers", "/")).toBeNull();
    expect(samePageTarget("/#faq", "/business")).toBeNull();
    expect(samePageTarget("/business/portal", "/business")).toBeNull();
    expect(samePageTarget("/contact?topic=business", "/contact")).toBeNull();
  });

  it("ignores other sites, mail and phone links", () => {
    expect(samePageTarget("https://kwanpay.app/", "/")).toBeNull();
    expect(samePageTarget("mailto:contact@kwanpay.app", "/")).toBeNull();
    expect(samePageTarget("tel:+233000000", "/")).toBeNull();
    expect(samePageTarget("//example.com/", "/")).toBeNull();
  });
});
