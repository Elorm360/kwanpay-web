// Finds payments for a business's payment request on Stellar, from any
// wallet, and records them. Used when the owner has the code open
// (dfns-wallet check-request) and by the background check (payment-worker).

import type { createClient } from "jsr:@supabase/supabase-js@2.119.2";
import { Buffer } from "node:buffer";
import { type IncomingTx, paymentsWithMemo, recentTransactions, verifyUsdcPayment } from "./stellar-read.ts";

type Admin = ReturnType<typeof createClient>;

export type CheckableRequest = {
  id: string;
  reference: string;
  business_id: string;
  amount: number | string;
  destination: string;
  memo_hash: string;
  status: string;
  expires_at: string;
};

export type RequestCheck =
  | { outcome: "paid"; txHash: string; from: string; kwanpayPayer: boolean }
  | { outcome: "not-recorded" }
  | { outcome: "none"; status: string; unmatched: Record<string, unknown>[] };

/// Looks for a payment to [request]: Circle USDC, the right amount, carrying
/// the request's memo. One made in time marks the request paid. Money for a
/// cancelled code, or sent after expiry, is still in the business's account:
/// it is recorded as unmatched so they can refund it. [recent] is the
/// account's recent history when the caller already has it.
export async function checkRequestOnStellar(
  // deno-lint-ignore no-explicit-any
  admin: Admin | any,
  request: CheckableRequest,
  recent?: IncomingTx[],
): Promise<RequestCheck> {
  const amount = Number(request.amount);
  const memoHex = Buffer.from(String(request.memo_hash), "base64").toString("hex");
  const expiresAt = new Date(request.expires_at).getTime();
  const cancelled = request.status !== "open";
  const unmatched: Record<string, unknown>[] = [];

  const history = recent ?? await recentTransactions(request.destination);
  for (const tx of paymentsWithMemo(history, memoHex)) {
    let from: string;
    try {
      from = await verifyUsdcPayment(String(tx.hash), memoHex, null, request.destination, amount);
    } catch {
      continue; // Same memo but not the right payment: keep looking.
    }
    const receivedAt = String(tx.created_at);
    // Paid in time counts, even if we only notice it after expiry.
    if (cancelled || new Date(receivedAt).getTime() > expiresAt) {
      const row = {
        request_id: request.id,
        business_id: request.business_id,
        tx_hash: String(tx.hash),
        from_address: from,
        amount,
        reason: cancelled ? "cancelled" : "expired",
        received_at: receivedAt,
      };
      const { error } = await admin.from("unmatched_payments")
        .upsert(row, { onConflict: "tx_hash", ignoreDuplicates: true });
      if (error) console.error("unmatched payment not recorded:", request.reference, tx.hash, error);
      unmatched.push({ txHash: row.tx_hash, from, amount, reason: row.reason, receivedAt });
      continue;
    }
    const { data: payer } = await admin
      .from("user_stellar_wallets")
      .select("user_id")
      .eq("address", from)
      .maybeSingle();
    const { error } = await admin.rpc("mark_payment_request_paid", {
      p_reference: request.reference,
      p_tx_hash: String(tx.hash),
      p_payer: payer?.user_id ?? null,
      p_from: from,
    });
    if (error) {
      console.error("payment found but not recorded:", request.reference, tx.hash, error);
      return { outcome: "not-recorded" };
    }
    return { outcome: "paid", txHash: String(tx.hash), from, kwanpayPayer: Boolean(payer) };
  }
  const status = cancelled ? request.status : Date.now() > expiresAt ? "expired" : "open";
  return { outcome: "none", status, unmatched };
}
