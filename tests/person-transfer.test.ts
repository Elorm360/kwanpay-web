import { describe, expect, it, vi } from "vitest";

import {
  certainlyNotSent,
  completeIfSent,
  type Look,
  type PersonTransfer,
  settleOldTransfers,
} from "../supabase/functions/_shared/person-transfer";

const transfer: PersonTransfer = {
  reference: "KWP-TXN-ABC123-X", amount: 5, source: "GA", destination: "GB", status: "pending", tx_hash: null,
};
const ok = () => vi.fn(async () => ({ error: null }));
const look = (over: Partial<Look> = {}): Look => ({ find: async () => "hash", verify: async () => {}, ...over });

describe("completeIfSent", () => {
  it("records a payment only after checking it", async () => {
    const order: string[] = [];
    const rpc = vi.fn(async (name: string) => { order.push(name); return { error: null }; });
    const result = await completeIfSent(rpc, look({ verify: async () => { order.push("verify"); } }), transfer);
    expect(result).toBe("hash");
    expect(order).toEqual(["verify", "complete_person_transfer"]);
  });

  it("records nothing when the payment is missing or doesn't match", async () => {
    const rpc = ok();
    expect(await completeIfSent(rpc, look({ find: async () => null }), transfer)).toBeNull();
    await expect(completeIfSent(rpc, look({ verify: async () => { throw new Error("wrong amount"); } }), transfer)).rejects.toThrow();
    expect(rpc).not.toHaveBeenCalled();
  });
});

describe("settleOldTransfers", () => {
  it("fails only what the network answered it doesn't have", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    const rpc = ok();
    const find = vi.fn()
      .mockResolvedValueOnce("hash")
      .mockResolvedValueOnce(null)
      .mockRejectedValueOnce(new Error("network down"));
    const three = ["1", "2", "3"].map((n) => ({ ...transfer, reference: `KWP-TXN-${n}` }));
    expect(await settleOldTransfers(rpc, look({ find }), three)).toEqual({ sent: 1, failed: 1 });
    expect(rpc.mock.calls).toEqual([
      ["complete_person_transfer", { p_reference: "KWP-TXN-1", p_tx_hash: "hash" }],
      ["fail_person_transfer", { p_reference: "KWP-TXN-2", p_only_old: true }],
    ]);
  });
});

describe("certainlyNotSent", () => {
  class DfnsError extends Error {}
  it("is true only for a signing failure or a clear refusal", () => {
    expect(certainlyNotSent(new DfnsError("no signature"))).toBe(true);
    expect(certainlyNotSent(Object.assign(new Error("rejected"), { codes: { transaction: "tx_bad_seq" } }))).toBe(true);
    expect(certainlyNotSent(Object.assign(new Error("timed out"), { codes: undefined }))).toBe(false);
    expect(certainlyNotSent(new TypeError("connection reset"))).toBe(false);
    expect(certainlyNotSent("odd")).toBe(false);
  });
});
