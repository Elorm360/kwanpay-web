import { describe, expect, it } from "vitest";

import { parsePersonLink } from "../lib/person-link";

describe("parsePersonLink", () => {
  it("reads a tag and an amount", () => {
    expect(parsePersonLink("Lily28", "2.5")).toEqual({ tag: "lily28", amount: "2.50" });
    expect(parsePersonLink("lily28")).toEqual({ tag: "lily28", amount: null });
  });

  it("ignores an amount that isn't one, and refuses what isn't a tag", () => {
    for (const amount of ["0", "-1", "1e9", "2.555", ["1", "2"]]) {
      expect(parsePersonLink("lily28", amount)?.amount).toBeNull();
    }
    for (const tag of ["ab", "1ama", "a__b", "ama_", "<script>", "a".repeat(21)]) {
      expect(parsePersonLink(tag)).toBeNull();
    }
  });
});
