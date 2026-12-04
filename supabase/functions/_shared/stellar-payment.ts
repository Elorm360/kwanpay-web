// USDC payments from a DFNS-held Stellar account.
//
// The user's account holds USDC but no XLM (its reserves are sponsored), so
// it cannot pay network fees. KwanPay's sponsor is the transaction source and
// pays the fee; the payment operation's source is the user's account, so the
// USDC leaves the user's account. DFNS signs for both, as in activation.
//
// Trade-off: every payment uses the sponsor's sequence number, so concurrent
// payments can collide (tx_bad_seq) and must be retried. Fine for Testnet
// volumes; before scale, move to fee-bump transactions or channel accounts.

import {
  Account,
  Asset,
  Memo,
  Operation,
  TransactionBuilder,
} from "npm:@stellar/stellar-base@13.1.0";
import { Buffer } from "node:buffer";
import { horizonAccount, HorizonError, type Party, signWithDfns, submit, TESTNET } from "./stellar-activation.ts";

type Json = Record<string, unknown>;

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

/// The memo every KwanPay payment carries: SHA-256 of its reference.
export function memoHashHex(reference: string): Promise<string> {
  return sha256Hex(reference.trim().toUpperCase());
}

/// A successful transaction involving [address] whose memo is [memoHex], if
/// one exists among its recent transactions. Lets a retry find a payment
/// that landed even though the first call's answer was lost.
export async function findPaymentByMemo(address: string, memoHex: string): Promise<string | null> {
  const res = await fetch(`${TESTNET.horizon}/accounts/${address}/transactions?order=desc&limit=50`);
  if (res.status === 404) return null;
  if (!res.ok) throw new HorizonError(`Horizon returned ${res.status} for the account's transactions`);
  const data = await res.json();
  const records = (data?._embedded?.records ?? []) as Json[];
  for (const tx of records) {
    if (tx.successful !== true || tx.memo_type !== "hash" || typeof tx.memo !== "string") continue;
    if (Buffer.from(tx.memo, "base64").toString("hex") === memoHex) return String(tx.hash);
  }
  return null;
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

/// Successful transactions sent to [address] carrying hash memo [memoHex],
/// newest first, from its recent history. Finds a payment for a request
/// whichever wallet sent it.
export async function findIncomingByMemo(address: string, memoHex: string): Promise<Json[]> {
  const res = await fetch(`${TESTNET.horizon}/accounts/${address}/transactions?order=desc&limit=100`);
  if (res.status === 404) return [];
  if (!res.ok) throw new HorizonError(`Horizon returned ${res.status} for the account's transactions`);
  const data = await res.json();
  const records = (data?._embedded?.records ?? []) as Json[];
  return records.filter((tx) =>
    tx.successful === true && tx.memo_type === "hash" && typeof tx.memo === "string" &&
    Buffer.from(tx.memo, "base64").toString("hex") === memoHex
  );
}

export function usdcBalance(account: Json): number {
  const balances = Array.isArray(account.balances) ? account.balances as Json[] : [];
  const usdc = balances.find((b) => b.asset_code === "USDC" && b.asset_issuer === TESTNET.usdcIssuer);
  return usdc ? Number(usdc.balance) : 0;
}

/// Sends [amount] Testnet USDC from [user] to [destination] with the hash
/// memo for [reference]; [sponsor] pays the fee. Returns the transaction hash.
export async function sponsoredUsdcPayment(
  sponsor: Party,
  user: Party,
  destination: string,
  amount: string,
  reference: string,
): Promise<string> {
  return sponsoredUsdcPaymentWithMemo(sponsor, user, destination, amount, await memoHashHex(reference));
}

/// Testnet only: the cheapest way, right now, to deliver [amount] test USDC
/// for XLM on the Stellar test network's exchange. Returns the XLM it costs
/// and the path to send it through, or null if there is no route.
export async function quoteTestUsdcForXlm(amount: string): Promise<{ xlm: number; path: Asset[] } | null> {
  const query = new URLSearchParams({
    source_assets: "native",
    destination_asset_type: "credit_alphanum4",
    destination_asset_code: "USDC",
    destination_asset_issuer: TESTNET.usdcIssuer,
    destination_amount: amount,
  });
  const res = await fetch(`${TESTNET.horizon}/paths/strict-receive?${query}`);
  if (!res.ok) throw new HorizonError(`Horizon returned ${res.status} for a test money route`);
  const records = ((await res.json())?._embedded?.records ?? []) as Json[];
  let best: Json | null = null;
  for (const r of records) {
    if (r.source_asset_type !== "native") continue;
    if (!best || Number(r.source_amount) < Number(best.source_amount)) best = r;
  }
  if (!best) return null;
  const path = ((best.path ?? []) as Json[]).map((p) =>
    p.asset_type === "native" ? Asset.native() : new Asset(String(p.asset_code), String(p.asset_issuer))
  );
  return { xlm: Number(best.source_amount), path };
}

/// Testnet only: [sponsor] converts some of its test XLM into exactly
/// [amount] test USDC and delivers it to [destination] in one operation.
/// Only the sponsor signs. Returns the transaction hash.
export async function sponsorSendsTestUsdc(
  sponsor: Party,
  destination: string,
  amount: string,
  quote: { xlm: number; path: Asset[] },
): Promise<string> {
  const sponsorAccount = await horizonAccount(sponsor.address);
  if (!sponsorAccount) throw new HorizonError("The sponsor account is not on Stellar");

  // Allow 20% for the price moving between quote and submit.
  const sendMax = (quote.xlm * 1.2).toFixed(7);
  const tx = new TransactionBuilder(
    new Account(sponsor.address, String(sponsorAccount.sequence)),
    { fee: "1000", networkPassphrase: TESTNET.passphrase },
  )
    .addOperation(Operation.pathPaymentStrictReceive({
      sendAsset: Asset.native(),
      sendMax,
      destination,
      destAsset: new Asset("USDC", TESTNET.usdcIssuer),
      destAmount: amount,
      path: quote.path,
    }))
    .addMemo(Memo.text("KwanPay beta test money"))
    .setTimeout(300)
    .build();

  await signWithDfns(tx, sponsor.walletId, sponsor.address);
  return await submit(tx);
}

/// As [sponsoredUsdcPayment], with the 32-byte hash memo given as hex.
export async function sponsoredUsdcPaymentWithMemo(
  sponsor: Party,
  user: Party,
  destination: string,
  amount: string,
  memoHex: string,
): Promise<string> {
  const sponsorAccount = await horizonAccount(sponsor.address);
  if (!sponsorAccount) throw new HorizonError("The sponsor account is not on Stellar");

  const tx = new TransactionBuilder(
    new Account(sponsor.address, String(sponsorAccount.sequence)),
    { fee: "1000", networkPassphrase: TESTNET.passphrase },
  )
    .addOperation(Operation.payment({
      source: user.address,
      destination,
      asset: new Asset("USDC", TESTNET.usdcIssuer),
      amount,
    }))
    .addMemo(Memo.hash(memoHex))
    .setTimeout(300)
    .build();

  await signWithDfns(tx, sponsor.walletId, sponsor.address);
  await signWithDfns(tx, user.walletId, user.address);
  return await submit(tx);
}
