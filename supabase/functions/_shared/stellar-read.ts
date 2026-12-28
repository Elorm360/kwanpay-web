// Reading payments from Stellar Testnet through Horizon. Holds no keys and
// signs nothing, so the background worker can use it on its own.

import { Buffer } from "node:buffer";

type Json = Record<string, unknown>;

export const TESTNET = {
  dfnsNetwork: "StellarTestnet",
  passphrase: "Test SDF Network ; September 2015",
  horizon: "https://horizon-testnet.stellar.org",
  usdcIssuer: "GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5",
};

export class HorizonError extends Error {
  constructor(message: string, readonly codes?: unknown) {
    super(message);
  }
}

/// The memo every KwanPay payment carries: SHA-256 of its reference.
export async function memoHashHex(reference: string): Promise<string> {
  const bytes = new TextEncoder().encode(reference.trim().toUpperCase());
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

/// Checks on Horizon that [txHash] succeeded with memo [memoHex] and holds a
/// Testnet USDC payment of [amount] to [to], from [from] (or from anyone
/// when [from] is null). Returns the sending account. Throws if not.
export async function verifyUsdcPayment(
  txHash: string,
  memoHex: string,
  from: string | null,
  to: string,
  amount: number,
): Promise<string> {
  const [txRes, opsRes] = await Promise.all([
    fetch(`${TESTNET.horizon}/transactions/${txHash}`),
    fetch(`${TESTNET.horizon}/transactions/${txHash}/operations?limit=20`),
  ]);
  if (!txRes.ok || !opsRes.ok) throw new HorizonError("Horizon did not find the payment");
  const tx = await txRes.json();
  if (tx.successful !== true) throw new HorizonError("The payment did not succeed on Stellar");
  if (tx.memo_type !== "hash" || Buffer.from(String(tx.memo ?? ""), "base64").toString("hex") !== memoHex) {
    throw new HorizonError("The payment memo does not match the request");
  }
  const ops = ((await opsRes.json())?._embedded?.records ?? []) as Json[];
  const match = ops.find((op) =>
    op.type === "payment" && op.asset_code === "USDC" && op.asset_issuer === TESTNET.usdcIssuer &&
    (from === null || op.from === from) && op.to === to &&
    Math.round(Number(op.amount) * 100) === Math.round(amount * 100)
  );
  if (!match) throw new HorizonError("Horizon does not show the expected USDC payment");
  return String(match.from);
}

export type IncomingTx = Json;

/// The last 100 transactions involving [address], newest first.
export async function recentTransactions(address: string): Promise<IncomingTx[]> {
  const res = await fetch(`${TESTNET.horizon}/accounts/${address}/transactions?order=desc&limit=100`);
  if (res.status === 404) return [];
  if (!res.ok) throw new HorizonError(`Horizon returned ${res.status} for the account's transactions`);
  const data = await res.json();
  return (data?._embedded?.records ?? []) as IncomingTx[];
}

/// The successful ones among [transactions] carrying hash memo [memoHex].
export function paymentsWithMemo(transactions: IncomingTx[], memoHex: string): IncomingTx[] {
  return transactions.filter((tx) =>
    tx.successful === true && tx.memo_type === "hash" && typeof tx.memo === "string" &&
    Buffer.from(tx.memo, "base64").toString("hex") === memoHex
  );
}
