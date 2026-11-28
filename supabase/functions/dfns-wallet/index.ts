// Recoverable Stellar Testnet wallets through DFNS (Deliverable 1).
//
// POST { "action": "health" }
//   Checks the DFNS secrets: a read with the token, then a full user-action
//   signature for a test request that is never sent. Creates nothing.
// POST { "action": "ensure-wallet" }   (signed-in KwanPay user)
//   Returns the user's DFNS StellarTestnet wallet, creating it once.
// POST { "action": "setup-sponsor" }   (signed-in user; runs once)
//   Creates KwanPay's sponsor wallet in DFNS and funds it on Testnet.
// POST { "action": "activate-wallet" } (signed-in KwanPay user)
//   Opens the user's wallet on Stellar with a USDC trustline, reserves
//   paid by the sponsor (CAP-33), setting up the sponsor first if needed.
//   See ../_shared/stellar-activation.ts.
// POST { "action": "pay-usdc", "reference": "KWP-TXN-..." }
//   Sends that pending KwanPay USDC payment from the user's DFNS wallet,
//   fee paid by the sponsor. See ../_shared/stellar-payment.ts.
// POST { "action": "record-phone-retirement", "txHash": "..." }
//   Checks on Horizon that the user's old phone account was merged into
//   their recoverable wallet, then records the phone key as retired.

import { createClient } from "jsr:@supabase/supabase-js@2.119.2";
import {
  dfnsConfigured,
  DfnsError,
  dfnsGet,
  dfnsPost,
  privateKeyShape,
  userActionToken,
} from "../_shared/dfns.ts";
import {
  fundWithFriendbot,
  hasUsdcTrustline,
  horizonAccount,
  HorizonError,
  sponsoredActivation,
  TESTNET,
} from "../_shared/stellar-activation.ts";
import {
  findPaymentByMemo,
  memoHashHex,
  sponsoredUsdcPayment,
  usdcBalance,
} from "../_shared/stellar-payment.ts";

const NETWORK = "StellarTestnet";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// Never echo provider responses: they can carry identifiers we don't expose.
function describe(error: unknown) {
  if (error instanceof DfnsError) return { error: error.message, status: error.status ?? null };
  return { error: error instanceof Error ? error.message : "Unexpected error", status: null };
}

async function health() {
  const missing = dfnsConfigured();
  if (missing.length) return json({ ok: false, missing }, 503);

  const result: Record<string, unknown> = { ok: false, network: NETWORK };
  try {
    result.apiHost = new URL(Deno.env.get("DFNS_API_URL")!.trim()).host;
  } catch {
    return json({ ...result, error: "DFNS_API_URL is not a valid URL" }, 503);
  }
  try {
    const list = await dfnsGet("/wallets?limit=1");
    result.read = "ok";
    result.walletsVisible = Array.isArray(list.items) ? list.items.length : null;
  } catch (error) {
    return json({ ...result, read: "failed", ...describe(error) }, 502);
  }
  try {
    // Sign a would-be wallet creation but never send it.
    const { format } = await userActionToken("POST", "/wallets", JSON.stringify({ network: NETWORK }));
    result.signing = "ok";
    result.signingFormat = format;
    result.ok = true;
  } catch (error) {
    return json({ ...result, signing: "failed", key: privateKeyShape(), ...describe(error) }, 502);
  }
  return json(result);
}

async function ensureWallet(req: Request) {
  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authHeader = req.headers.get("Authorization") ?? "";

  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } } });
  const { data: { user }, error: userError } = await userClient.auth.getUser();
  if (userError || !user) return json({ error: "Sign in to KwanPay first" }, 401);

  const admin = createClient(url, serviceKey);
  const { data: existing, error: readError } = await admin
    .from("user_stellar_wallets")
    .select("provider_wallet_id, address, network, activated_at")
    .eq("user_id", user.id)
    .maybeSingle();
  if (readError) return json({ error: "Could not read your wallet" }, 500);
  if (existing) return json({ wallet: existing, created: false });

  const missing = dfnsConfigured();
  if (missing.length) return json({ error: "Wallet provider is not configured" }, 503);

  try {
    // externalId makes the call idempotent on DFNS's side for this user.
    const wallet = await dfnsPost("/wallets", {
      network: NETWORK,
      name: `kwanpay-${user.id.slice(0, 8)}`,
      externalId: user.id,
    });
    const row = {
      user_id: user.id,
      provider: "dfns",
      provider_wallet_id: String(wallet.id),
      network: NETWORK,
      address: typeof wallet.address === "string" ? wallet.address : null,
    };
    const { error: insertError } = await admin.from("user_stellar_wallets").insert(row);
    if (insertError) {
      // A parallel request may have won the race; return what is stored.
      const { data: stored } = await admin
        .from("user_stellar_wallets")
        .select("provider_wallet_id, address, network, activated_at")
        .eq("user_id", user.id)
        .maybeSingle();
      if (stored) return json({ wallet: stored, created: false });
      return json({ error: "Wallet created but could not be saved" }, 500);
    }
    return json({
      wallet: { provider_wallet_id: row.provider_wallet_id, address: row.address, network: NETWORK, activated_at: null },
      created: true,
    });
  } catch (error) {
    return json(describe(error), 502);
  }
}

async function signedInUser(req: Request) {
  const url = Deno.env.get("SUPABASE_URL")!;
  const userClient = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: { user } } = await userClient.auth.getUser();
  return { user, admin: createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!) };
}

function describeAny(error: unknown) {
  if (error instanceof HorizonError) return { error: error.message, status: null };
  return describe(error);
}

type Admin = Awaited<ReturnType<typeof signedInUser>>["admin"];

// KwanPay's sponsor account: a DFNS wallet funded by Friendbot on Testnet.
// Created once; later calls return the stored one.
async function ensureSponsor(admin: Admin): Promise<{ provider_wallet_id: string; address: string; created: boolean }> {
  const { data: existing } = await admin
    .from("stellar_sponsor_wallets")
    .select("provider_wallet_id, address")
    .eq("network", NETWORK)
    .maybeSingle();
  if (existing) return { ...existing, created: false };

  const wallet = await dfnsPost("/wallets", {
    network: NETWORK,
    name: "kwanpay-sponsor-testnet",
    externalId: "kwanpay-sponsor-testnet",
  });
  let address = typeof wallet.address === "string" ? wallet.address : null;
  if (!address) {
    const fresh = await dfnsGet(`/wallets/${wallet.id}`);
    address = typeof fresh.address === "string" ? fresh.address : null;
  }
  if (!address) throw new DfnsError("DFNS has not assigned the sponsor an address yet", 502);

  await fundWithFriendbot(address);
  const row = { network: NETWORK, provider_wallet_id: String(wallet.id), address };
  const { error } = await admin.from("stellar_sponsor_wallets").insert(row);
  if (error) throw new DfnsError("Sponsor created but could not be saved", 500);
  return { provider_wallet_id: row.provider_wallet_id, address, created: true };
}

async function setupSponsor(req: Request) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);
  try {
    const sponsor = await ensureSponsor(admin);
    return json({ sponsor: sponsor.address, created: sponsor.created });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

// Opens the user's DFNS wallet on Stellar with a USDC trustline, reserves
// paid by KwanPay's sponsor. Safe to repeat.
async function activateWallet(req: Request) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const columns = "provider_wallet_id, address, network, activated_at, activation_tx_hash, sponsored_by";
  const { data: wallet } = await admin
    .from("user_stellar_wallets")
    .select(columns)
    .eq("user_id", user.id)
    .maybeSingle();
  if (!wallet) return json({ error: "Create your recoverable wallet first" }, 409);
  if (wallet.activated_at) return json({ wallet, activated: false });
  if (!wallet.address) return json({ error: "Your wallet has no Stellar address yet" }, 409);

  try {
    const sponsor = await ensureSponsor(admin);
    let txHash: string | null = null;
    const onChain = await horizonAccount(wallet.address);
    if (!onChain) {
      txHash = await sponsoredActivation(
        { walletId: sponsor.provider_wallet_id, address: sponsor.address },
        { walletId: wallet.provider_wallet_id, address: wallet.address },
      );
    } else if (!hasUsdcTrustline(onChain)) {
      return json({ error: "Account exists without a USDC trustline; needs a separate fix" }, 409);
    }
    const update = {
      activated_at: new Date().toISOString(),
      activation_tx_hash: txHash,
      sponsored_by: txHash ? sponsor.address : null,
    };
    const { data: saved, error } = await admin
      .from("user_stellar_wallets")
      .update(update)
      .eq("user_id", user.id)
      .select(columns)
      .single();
    if (error) return json({ error: "Activated on Stellar but could not be saved", txHash }, 500);
    return json({ wallet: saved, activated: true });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

// Sends a recorded KwanPay USDC payment from the user's DFNS wallet. The
// amount and destination come from the pending transaction, never from the
// client. Returns the Stellar hash; the app then calls
// verify-stellar-usdc-payment, which confirms it independently on Horizon.
async function payUsdc(req: Request, body: Record<string, unknown>) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const reference = String(body.reference ?? "").trim().toUpperCase();
  if (!reference) return json({ error: "Missing payment reference" }, 400);

  const { data: txn } = await admin
    .from("transactions")
    .select("type, provider, status, amount, currency, provider_reference")
    .eq("reference", reference)
    .eq("wallet_id", user.id)
    .maybeSingle();
  if (!txn) return json({ error: "Payment not found" }, 404);
  if (txn.type !== "Payment" || txn.provider !== "stellar_testnet") {
    return json({ error: "Not a Stellar USDC payment" }, 400);
  }
  if (txn.status !== "Pending") return json({ error: "This payment is no longer pending" }, 409);
  const destination = String(txn.provider_reference ?? "");
  if (!/^G[A-Z2-7]{55}$/.test(destination)) {
    return json({ error: "This payment has no Stellar destination" }, 400);
  }
  const amount = Number(txn.amount);
  if (!(amount > 0)) return json({ error: "Invalid payment amount" }, 400);

  const { data: wallet } = await admin
    .from("user_stellar_wallets")
    .select("provider_wallet_id, address, activated_at")
    .eq("user_id", user.id)
    .maybeSingle();
  if (!wallet?.address || !wallet.activated_at) {
    return json({ error: "Open your recoverable wallet on Stellar first" }, 409);
  }

  try {
    // A retry after a lost answer: the first send may have landed.
    const memo = await memoHashHex(reference);
    const earlier = await findPaymentByMemo(wallet.address, memo);
    if (earlier) return json({ txHash: earlier, alreadySent: true });

    const account = await horizonAccount(wallet.address);
    if (!account) return json({ error: "Your wallet is not on Stellar" }, 409);
    if (usdcBalance(account) < amount) {
      return json({ error: `Your recoverable wallet has ${usdcBalance(account).toFixed(2)} Testnet USDC` }, 409);
    }

    const sponsor = await ensureSponsor(admin);
    const txHash = await sponsoredUsdcPayment(
      { walletId: sponsor.provider_wallet_id, address: sponsor.address },
      { walletId: wallet.provider_wallet_id, address: wallet.address },
      destination,
      amount.toFixed(2),
      reference,
    );
    return json({ txHash, alreadySent: false });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

// Records that the user's old phone-held account was closed into their
// recoverable wallet. Trusts nothing from the client but the hash: Horizon
// must show a successful account merge from the phone address stored in
// wallets.stellar_public_key into this user's DFNS address, and the phone
// account must no longer exist.
async function recordPhoneRetirement(req: Request, body: Record<string, unknown>) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const txHash = String(body.txHash ?? "").trim().toLowerCase();
  if (!/^[a-f0-9]{64}$/.test(txHash)) return json({ error: "Invalid transaction hash" }, 400);

  const columns = "provider_wallet_id, address, network, activated_at, activation_tx_hash, sponsored_by";
  const [{ data: phone }, { data: wallet }] = await Promise.all([
    admin.from("wallets").select("stellar_public_key").eq("id", user.id).maybeSingle(),
    admin.from("user_stellar_wallets").select(columns).eq("user_id", user.id).maybeSingle(),
  ]);
  const phoneAddress = String(phone?.stellar_public_key ?? "");
  if (!wallet?.address || !/^G[A-Z2-7]{55}$/.test(phoneAddress)) {
    return json({ error: "No phone account or recoverable wallet on record" }, 409);
  }

  try {
    const [txRes, opsRes] = await Promise.all([
      fetch(`${TESTNET.horizon}/transactions/${txHash}`),
      fetch(`${TESTNET.horizon}/transactions/${txHash}/operations?limit=20`),
    ]);
    if (!txRes.ok || !opsRes.ok) return json({ error: "Horizon did not find that transaction" }, 400);
    const tx = await txRes.json();
    const ops = ((await opsRes.json())?._embedded?.records ?? []) as Record<string, unknown>[];
    if (tx.successful !== true) return json({ error: "That transaction did not succeed" }, 400);
    const merged = ops.some((op) =>
      op.type === "account_merge" && op.account === phoneAddress && op.into === wallet.address
    );
    if (!merged) return json({ error: "That transaction did not close your phone account into your wallet" }, 400);
    if (await horizonAccount(phoneAddress)) return json({ error: "The phone account still exists" }, 409);

    const { data: saved, error } = await admin
      .from("user_stellar_wallets")
      .update({
        retired_phone_address: phoneAddress,
        phone_retirement_tx_hash: txHash,
        phone_key_retired_at: new Date().toISOString(),
      })
      .eq("user_id", user.id)
      .select(columns)
      .single();
    if (error) return json({ error: "Could not record the move" }, 500);
    return json({ wallet: saved, recorded: true });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  let action = "";
  let body: Record<string, unknown> = {};
  try {
    body = (await req.json()) ?? {};
    action = String(body.action ?? "");
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }

  if (action === "health") return health();
  if (action === "ensure-wallet") return ensureWallet(req);
  if (action === "setup-sponsor") return setupSponsor(req);
  if (action === "activate-wallet") return activateWallet(req);
  if (action === "pay-usdc") return payUsdc(req, body);
  if (action === "record-phone-retirement") return recordPhoneRetirement(req, body);
  return json({ error: "Unknown action" }, 400);
});
