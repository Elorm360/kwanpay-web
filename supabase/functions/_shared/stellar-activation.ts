// Sponsored activation of a DFNS-held Stellar account (CAP-33).
//
// One transaction, paid for by KwanPay's sponsor account:
//   1. BeginSponsoringFutureReserves(user)      source: sponsor
//   2. CreateAccount(user, starting balance 0)  source: sponsor
//   3. ChangeTrust(USDC)                        source: user
//   4. EndSponsoringFutureReserves              source: user
// The sponsor pays the fee and both base reserves, so the user needs no XLM
// and the account is attributable to KwanPay onchain. Both accounts are DFNS
// wallets: DFNS signs, KwanPay checks each signature, then submits to Horizon.

import {
  Account,
  Asset,
  Keypair,
  Networks,
  Operation,
  TransactionBuilder,
} from "npm:@stellar/stellar-base@13.1.0";
import type { Transaction } from "npm:@stellar/stellar-base@13.1.0";
import { Buffer } from "node:buffer";
import { DfnsError, dfnsGet, dfnsSignStellarTransaction } from "./dfns.ts";

type Json = Record<string, unknown>;

export const TESTNET = {
  dfnsNetwork: "StellarTestnet",
  passphrase: Networks.TESTNET,
  horizon: "https://horizon-testnet.stellar.org",
  usdcIssuer: "GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5",
};

export class HorizonError extends Error {
  constructor(message: string, readonly codes?: unknown) {
    super(message);
  }
}

/// The account as Horizon sees it, or null if it does not exist yet.
export async function horizonAccount(address: string): Promise<Json | null> {
  const res = await fetch(`${TESTNET.horizon}/accounts/${address}`);
  if (res.status === 404) return null;
  if (!res.ok) throw new HorizonError(`Horizon returned ${res.status} for the account`);
  return await res.json();
}

export function hasUsdcTrustline(account: Json): boolean {
  const balances = Array.isArray(account.balances) ? account.balances as Json[] : [];
  return balances.some((b) => b.asset_code === "USDC" && b.asset_issuer === TESTNET.usdcIssuer);
}

/// Testnet only: Friendbot funds a new account with test XLM.
export async function fundWithFriendbot(address: string): Promise<void> {
  const res = await fetch(`https://friendbot.stellar.org/?addr=${encodeURIComponent(address)}`);
  if (!res.ok && (await horizonAccount(address)) === null) {
    throw new HorizonError(`Friendbot could not fund the sponsor (${res.status})`);
  }
}

const fromHex = (hex: string) =>
  Uint8Array.from((hex.replace(/^0x/, "").match(/../g) ?? []).map((h) => parseInt(h, 16)));
const toHex = (bytes: Uint8Array) => Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");

/// DFNS's docs don't say how a Stellar signature comes back, so collect
/// every plausible 64-byte form and keep the one that verifies.
function signatureCandidates(request: Json, passphrase: string): Uint8Array[] {
  const out: Uint8Array[] = [];
  const add = (hex: unknown) => {
    if (typeof hex !== "string") return;
    const bytes = fromHex(hex);
    if (bytes.length === 64) out.push(bytes);
  };
  const sigs = [request.signature, ...(Array.isArray(request.signatures) ? request.signatures : [])];
  for (const sig of sigs) {
    if (!sig || typeof sig !== "object") continue;
    const s = sig as Json;
    add(s.encoded);
    if (typeof s.r === "string" && typeof s.s === "string") {
      add(s.r.replace(/^0x/, "") + s.s.replace(/^0x/, ""));
    }
  }
  // signedData may be the whole signed envelope.
  if (typeof request.signedData === "string") {
    try {
      const bytes = fromHex(request.signedData);
      let binary = "";
      for (const b of bytes) binary += String.fromCharCode(b);
      const signed = TransactionBuilder.fromXDR(btoa(binary), passphrase) as Transaction;
      for (const d of signed.signatures) out.push(new Uint8Array(d.signature()));
    } catch {
      add(request.signedData);
    }
  }
  return out;
}

export async function signWithDfns(tx: Transaction, walletId: string, address: string): Promise<void> {
  const wallet = await dfnsGet(`/wallets/${walletId}`);
  const keyId = (wallet.signingKey as Json | undefined)?.id;
  if (typeof keyId !== "string") throw new DfnsError("DFNS wallet has no signing key id", 502);

  const envelopeHex = toHex(new Uint8Array(tx.toEnvelope().toXDR()));
  const request = await dfnsSignStellarTransaction(keyId, TESTNET.dfnsNetwork, envelopeHex);

  const hash = tx.hash();
  const keypair = Keypair.fromPublicKey(address);
  // stellar-base's verify calls Buffer#toJSON, so plain Uint8Arrays throw.
  const good = signatureCandidates(request, TESTNET.passphrase)
    .find((sig) => keypair.verify(hash, Buffer.from(sig)));
  if (!good) {
    const shape = Object.keys(request).filter((k) => request[k] != null).join(", ");
    throw new DfnsError(`No valid Stellar signature in the DFNS response (fields: ${shape})`, 502);
  }
  let binary = "";
  for (const b of good) binary += String.fromCharCode(b);
  tx.addSignature(address, btoa(binary));
}

export async function submit(tx: Transaction): Promise<string> {
  const res = await fetch(`${TESTNET.horizon}/transactions`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ tx: tx.toEnvelope().toXDR("base64") }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const codes = data?.extras?.result_codes;
    throw new HorizonError(`Stellar rejected the transaction: ${JSON.stringify(codes ?? data?.title ?? res.status)}`, codes);
  }
  return String(data.hash);
}

export interface Party {
  walletId: string;
  address: string;
}

/// Opens [user] on Stellar with a USDC trustline, all reserves paid by
/// [sponsor]. Returns the transaction hash.
export async function sponsoredActivation(sponsor: Party, user: Party): Promise<string> {
  const sponsorAccount = await horizonAccount(sponsor.address);
  if (!sponsorAccount) throw new HorizonError("The sponsor account is not on Stellar");

  const tx = new TransactionBuilder(
    new Account(sponsor.address, String(sponsorAccount.sequence)),
    { fee: "1000", networkPassphrase: TESTNET.passphrase },
  )
    .addOperation(Operation.beginSponsoringFutureReserves({ sponsoredId: user.address }))
    .addOperation(Operation.createAccount({ destination: user.address, startingBalance: "0" }))
    .addOperation(Operation.changeTrust({ asset: new Asset("USDC", TESTNET.usdcIssuer), source: user.address }))
    .addOperation(Operation.endSponsoringFutureReserves({ source: user.address }))
    .setTimeout(300)
    .build();

  await signWithDfns(tx, sponsor.walletId, sponsor.address);
  await signWithDfns(tx, user.walletId, user.address);
  return await submit(tx);
}
