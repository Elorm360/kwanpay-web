// Settling a send to a KwanPay tag from what the network shows. No npm
// imports, so tests/person-transfer.test.ts can run it.

export type PersonTransfer = {
  reference: string;
  amount: number;
  source: string;
  destination: string;
  status: string;
  tx_hash: string | null;
};

export type Look = {
  /** The payment's hash if the network has it, else null. */
  find: (source: string, reference: string) => Promise<string | null>;
  /** Throws unless the payment is exactly this transfer. */
  verify: (txHash: string, transfer: PersonTransfer) => Promise<void>;
};

type Rpc = (name: string, args: Record<string, unknown>) => PromiseLike<{ error: { message: string } | null }>;

/** Records the transfer as sent if the network has it. Null if it doesn't. */
export async function completeIfSent(rpc: Rpc, look: Look, transfer: PersonTransfer, known?: string): Promise<string | null> {
  const txHash = known ?? await look.find(transfer.source, transfer.reference);
  if (!txHash) return null;
  await look.verify(txHash, transfer);
  const { error } = await rpc("complete_person_transfer", { p_reference: transfer.reference, p_tx_hash: txHash });
  if (error) throw new Error(`complete_person_transfer: ${error.message}`);
  return txHash;
}

/**
 * For transfers old enough to have landed or expired (person_transfers_due):
 * sent if the network has them, failed if it doesn't. If the network can't
 * be read, they stay as they are for next time.
 */
export async function settleOldTransfers(rpc: Rpc, look: Look, transfers: PersonTransfer[]) {
  let sent = 0, failed = 0;
  for (const transfer of transfers) {
    try {
      if (await completeIfSent(rpc, look, transfer)) {
        sent++;
        continue;
      }
      const { error } = await rpc("fail_person_transfer", {
        p_reference: transfer.reference,
        p_only_old: true,
      });
      if (error) throw new Error(`fail_person_transfer: ${error.message}`);
      failed++;
    } catch (failure) {
      console.error("settling a transfer failed:", transfer.reference, failure instanceof Error ? failure.message : "error");
    }
  }
  return { sent, failed };
}

/**
 * True when an error means the money certainly did not move: signing failed
 * (nothing was submitted), or the network answered with a refusal. Anything
 * else, such as a timeout, may still have gone through.
 */
export function certainlyNotSent(error: unknown): boolean {
  if (!(error instanceof Error)) return false;
  if (error.name === "DfnsError" || error.constructor.name === "DfnsError") return true;
  return (error as { codes?: unknown }).codes != null;
}
