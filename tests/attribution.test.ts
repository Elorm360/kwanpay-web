import { describe, expect, it } from "vitest";

import { parseAttribution } from "../lib/attribution";
import { leadSubmissionSchema } from "../lib/lead-schema";

describe("parseAttribution", () => {
  it("keeps utm tags, lowercased and trimmed", () => {
    expect(
      parseAttribution("?utm_source=TikTok&utm_campaign=ghana-trip&utm_content=t1", "", "www.kwanpay.app")
    ).toEqual({ utm_source: "tiktok", utm_campaign: "ghana-trip", utm_content: "t1" });
  });

  it("records an outside referring site but not our own", () => {
    expect(parseAttribution("", "https://t.co/abc", "www.kwanpay.app")).toEqual({
      referrer_host: "t.co",
    });
    expect(parseAttribution("", "https://kwanpay.app/travelers", "www.kwanpay.app")).toBeNull();
    expect(parseAttribution("", "https://www.kwanpay.app/", "kwanpay.app")).toBeNull();
  });

  it("drops values with unexpected characters", () => {
    expect(parseAttribution("?utm_source=%3Cscript%3E&utm_medium=social", "", "kwanpay.app")).toEqual({
      utm_medium: "social",
    });
  });

  it("returns null when there is nothing to keep", () => {
    expect(parseAttribution("?ref=abc", "not a url", "kwanpay.app")).toBeNull();
  });
});

describe("lead submission attribution", () => {
  const signup = {
    source: "waitlist",
    full_name: "Ama Mensah",
    email: "ama@example.com",
    country: "Ghana",
    audience_role: "Traveler",
  };

  it("accepts a sign-up with attribution", () => {
    const result = leadSubmissionSchema.parse({
      ...signup,
      attribution: { utm_source: "x", utm_campaign: "dec26" },
    });
    expect(result.attribution).toEqual({ utm_source: "x", utm_campaign: "dec26" });
  });

  it("never rejects a sign-up because of bad attribution", () => {
    const result = leadSubmissionSchema.safeParse({
      ...signup,
      attribution: { utm_source: "<b>bad</b>", extra: 1 },
    });
    expect(result.success).toBe(true);
    if (result.success) expect(result.data.attribution).toBeUndefined();
  });

  it("still accepts a sign-up without attribution", () => {
    expect(leadSubmissionSchema.safeParse(signup).success).toBe(true);
  });
});
