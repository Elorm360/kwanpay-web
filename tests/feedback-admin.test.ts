import { describe, expect, it } from "vitest";

import { feedbackUpdateSchema } from "../lib/feedback-admin";

describe("feedbackUpdateSchema", () => {
  it("accepts marking done with a trimmed note", () => {
    const r = feedbackUpdateSchema.safeParse({ status: "done", note: "  Fixed in 1.0.1 " });
    expect(r.success && r.data.note).toBe("Fixed in 1.0.1");
  });

  it("rejects unknown statuses and long notes", () => {
    expect(feedbackUpdateSchema.safeParse({ status: "archived" }).success).toBe(false);
    expect(
      feedbackUpdateSchema.safeParse({ status: "done", note: "x".repeat(1001) }).success
    ).toBe(false);
  });
});
