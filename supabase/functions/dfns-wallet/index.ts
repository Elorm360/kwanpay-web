// Recoverable Stellar Testnet wallets through DFNS (Deliverable 1).
//
// POST { "action": "health" }
//   Checks the DFNS secrets: a read with the token, then a full user-action
//   signature for a test request that is never sent. Creates nothing.
// POST { "action": "ensure-wallet" }   (signed-in KwanPay user)
//   Returns the user's DFNS StellarTestnet wallet, creating it once if
//   their account is finished and there is room (see createWallet).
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
// POST { "action": "ensure-business-wallet" } (owner of an approved business)
//   Gives the business a DFNS receiving wallet, opened and sponsored.
// POST { "action": "pay-request", "reference": "KWP-REQ-..." }
//   Pays a business's QR payment request from the traveler's DFNS wallet,
//   verifies it on Horizon and marks the request paid.
// POST { "action": "send-to-tag", "reference": "KWP-TXN-...", "tag", "amount",
//        "note"?, "requestId"? }
//   Sends USDC to another KwanPay user. Repeating a reference checks on the
//   first try; it can never pay twice. See ../_shared/person-transfer.ts.
// POST { "action": "claim-test-money" } (signed-in user with an opened wallet)
//   Private beta: sends the tester's one-time free test dollars (Testnet USDC,
//   no real value), bought with the sponsor's test XLM. Also runs on activation.
// POST { "action": "demo-payment" } (signed-in user)
//   Private beta: a payment code from KwanPay Demo Café for the tester to pay
//   with test dollars (their open one, or a new one). Sets the café up once.
// POST { "action": "check-request", "reference": "KWP-REQ-..." } (business owner)
//   Finds a payment for the request on Stellar from any wallet and marks it
//   paid once verified.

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
  quoteTestUsdcForXlm,
  sponsoredUsdcPayment,
  sponsoredUsdcPaymentWithMemo,
  sponsorSendsTestUsdc,
  usdcBalance,
  verifyUsdcPayment,
} from "../_shared/stellar-payment.ts";
import { checkRequestOnStellar } from "../_shared/request-check.ts";
import { certainlyNotSent, completeIfSent, type Look, type PersonTransfer } from "../_shared/person-transfer.ts";
import { Buffer } from "node:buffer";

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
// Provider and database errors are logged here and replaced with calm
// text: their messages can carry hosts, paths and internal details.
function describe(error: unknown) {
  if (error instanceof NoWalletPlace) return { error: error.message, status: 503 };
  console.error("dfns-wallet error:", error);
  if (error instanceof DfnsError) {
    return { error: "The wallet service didn't respond as expected. Try again in a moment.", status: error.status ?? null };
  }
  return { error: "Something went wrong. Try again in a moment.", status: null };
}

// The provider plan allows a fixed number of wallets, so each one is asked
// for in the database first (migration wallet_limits).
const NO_PLACE: Record<string, string> = {
  setup: "Finish setting up your account first. Add your country and phone number.",
  today: "New wallets are paused for today. Try again tomorrow.",
  full: "We can't open new wallets right now. Try again another day.",
};
class NoWalletPlace extends Error {}

/// Makes a wallet at the provider. The only place that does. Safe to
/// repeat: externalId makes the provider return the same wallet.
async function createWallet(
  admin: Admin,
  kind: "person" | "business" | "sponsor" | "demo",
  subject: string,
  details: { name: string; externalId: string },
) {
  const place = { p_kind: kind, p_subject: subject };
  const { data: answer, error } = await admin.rpc("reserve_wallet_place", place);
  if (error) throw error;
  if (answer !== "ok") {
    console.error("no wallet place:", kind, answer);
    throw new NoWalletPlace(NO_PLACE[answer] ?? NO_PLACE.full);
  }
  const settle = async (created: boolean) => {
    const { error } = await admin.rpc("settle_wallet_place", { ...place, p_created: created });
    if (error) console.error("wallet place not settled:", kind, subject, error);
  };
  try {
    const wallet = await dfnsPost("/wallets", { network: NETWORK, ...details });
    await settle(true);
    return wallet;
  } catch (failure) {
    // Refused outright, so nothing was made. After a timeout or a server
    // error it may have been: the place is kept and frees itself later.
    const status = failure instanceof DfnsError ? failure.status : undefined;
    if (status && status >= 400 && status < 500 && status !== 408 && status !== 409) await settle(false);
    throw failure;
  }
}

// Configuration check for KwanPay operators. Needs the service role key:
// it reveals which provider host and key format are configured.
async function health(req: Request) {
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!serviceKey || req.headers.get("Authorization") !== `Bearer ${serviceKey}`) {
    return json({ error: "Unknown action" }, 400);
  }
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
    const wallet = await createWallet(admin, "person", user.id, {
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
  if (error instanceof HorizonError) {
    console.error("dfns-wallet Stellar error:", error);
    return { error: "The Stellar network didn't accept that. Try again in a moment.", status: null };
  }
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

  const wallet = await createWallet(admin, "sponsor", NETWORK, {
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

// Every wallet KwanPay opens costs the sponsor about 1.5 XLM in reserves.
// A daily cap (SPONSOR_DAILY_ACTIVATIONS, default 100) and a balance check
// stop mass sign-ups from draining it.
const ACTIVATION_COST_XLM = 2; // 1.5 XLM of reserves plus a margin for fees
const PAUSED_TODAY = "New wallets are paused for today. Try again tomorrow.";
const PAUSED_NOW = "New wallets are paused for a moment. Try again later.";

function dailyActivationCap() {
  const cap = Number(Deno.env.get("SPONSOR_DAILY_ACTIVATIONS") ?? "100");
  return Number.isFinite(cap) && cap >= 0 ? Math.floor(cap) : 100;
}

// XLM the sponsor can spend without dropping below its own minimum balance.
function spendableXlm(account: Record<string, unknown>) {
  const balances = Array.isArray(account.balances) ? account.balances as Record<string, unknown>[] : [];
  const native = Number(balances.find((b) => b.asset_type === "native")?.balance ?? 0);
  const entries = Number(account.subentry_count ?? 0) +
    Number(account.num_sponsoring ?? 0) - Number(account.num_sponsored ?? 0);
  return native - (2 + entries) * 0.5;
}

// Runs [open] (which puts a sponsored account on Stellar) only if today's
// cap and the sponsor's balance allow it. Returns an error message instead
// when paused.
async function withSponsoredActivation<T>(
  admin: Admin,
  sponsorAddress: string,
  kind: "user" | "business",
  subject: string,
  open: () => Promise<T>,
): Promise<{ result: T } | { paused: string }> {
  const sponsorAccount = await horizonAccount(sponsorAddress);
  if (!sponsorAccount || spendableXlm(sponsorAccount) < ACTIVATION_COST_XLM) {
    console.error("Sponsor balance too low to open wallets:", sponsorAddress);
    return { paused: PAUSED_NOW };
  }
  const { data: slot, error } = await admin.rpc("reserve_sponsored_activation", {
    p_kind: kind,
    p_subject: subject,
    p_daily_cap: dailyActivationCap(),
  });
  if (error) {
    console.error("reserve_sponsored_activation failed:", error);
    return { paused: PAUSED_NOW };
  }
  if (!slot) {
    console.error("Daily sponsored activation cap reached");
    return { paused: PAUSED_TODAY };
  }
  try {
    return { result: await open() };
  } catch (error) {
    // Nothing was opened on Stellar; give today's place back.
    await admin.rpc("release_sponsored_activation", { p_id: slot });
    throw error;
  }
}

// Private beta: every tester's wallet gets free test dollars once, so
// nobody has to use a faucet website. BETA_TEST_MONEY_USDC sets the amount
// (default 50; 0 turns it off). Testnet USDC has no real value.
function betaTestMoneyAmount() {
  const amount = Number(Deno.env.get("BETA_TEST_MONEY_USDC") ?? "50");
  return Number.isFinite(amount) && amount > 0 ? Math.min(amount, 500) : 0;
}

type Grant =
  | { granted: true; amount: number; txHash: string }
  | { granted: false; reason: "already" | "off" | "unavailable" };

async function grantTestMoney(admin: Admin, userId: string, address: string): Promise<Grant> {
  const amount = betaTestMoneyAmount();
  if (!amount) return { granted: false, reason: "off" };

  // The row reserves the grant first: the primary key makes it once only.
  const { error: reserveError } = await admin
    .from("beta_test_money_grants")
    .insert({ user_id: userId, amount });
  if (reserveError) {
    if (reserveError.code === "23505") return { granted: false, reason: "already" };
    console.error("Test money reservation failed:", reserveError);
    return { granted: false, reason: "unavailable" };
  }
  const giveBack = () => admin.from("beta_test_money_grants").delete().eq("user_id", userId).is("tx_hash", null);

  try {
    const sponsor = await ensureSponsor(admin);
    const destAmount = amount.toFixed(2);
    const quote = await quoteTestUsdcForXlm(destAmount);
    const sponsorAccount = await horizonAccount(sponsor.address);
    if (!quote || !sponsorAccount || spendableXlm(sponsorAccount) < quote.xlm * 1.2 + ACTIVATION_COST_XLM) {
      console.error("No test money route or sponsor too low:", quote?.xlm ?? null);
      await giveBack();
      return { granted: false, reason: "unavailable" };
    }
    const txHash = await sponsorSendsTestUsdc(
      { walletId: sponsor.provider_wallet_id, address: sponsor.address },
      address,
      destAmount,
      quote,
    );
    await admin.from("beta_test_money_grants").update({ tx_hash: txHash }).eq("user_id", userId);
    return { granted: true, amount, txHash };
  } catch (error) {
    console.error("Test money grant failed:", error);
    await giveBack();
    return { granted: false, reason: "unavailable" };
  }
}

// Private beta: "Try a demo payment". KwanPay Demo Café is an approved
// business with its own Testnet receiving wallet, owned by a system account
// nobody can sign in to (random password, never stored), and marked
// is_demo so it stays off the business list. Set up on first use.
const DEMO_OWNER_EMAIL = "demo-cafe@kwanpay.app";
const DEMO_MENU: Array<[string, number]> = [
  ["Jollof rice and a cold drink", 6.5],
  ["Coffee and a meat pie", 3.2],
  ["Kelewele and grilled tilapia", 9.8],
  ["Fresh coconut", 1.5],
  ["Waakye with egg and shito", 4.75],
];

async function ensureDemoBusiness(admin: Admin): Promise<{ id: string; address: string }> {
  const { data: existing } = await admin
    .from("businesses")
    .select("id, stellar_receiving_key, receiving_wallet_id")
    .eq("is_demo", true)
    .maybeSingle();
  if (existing?.stellar_receiving_key) return { id: existing.id, address: existing.stellar_receiving_key };

  let businessId = existing?.id as string | undefined;
  if (!businessId) {
    const { data: listed, error: listError } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 });
    if (listError) throw new DfnsError("Could not look up the demo café owner", 500);
    let owner = listed.users.find((u) => u.email?.toLowerCase() === DEMO_OWNER_EMAIL);
    if (!owner) {
      // Random and never stored. Meets the project's password rules (lower
      // and upper case, a digit, a symbol) within the 72-character limit.
      const password = `Kp7!${crypto.randomUUID()}${crypto.randomUUID().toUpperCase().slice(0, 20)}`;
      const { data: created, error } = await admin.auth.admin.createUser({
        email: DEMO_OWNER_EMAIL,
        password,
        email_confirm: true,
        user_metadata: { full_name: "KwanPay Demo Café", system: true },
      });
      if (error || !created.user) throw new DfnsError("Could not create the demo café owner", 500);
      owner = created.user;
    }
    const { data: inserted, error: insertError } = await admin
      .from("businesses")
      .insert({
        owner_id: owner.id,
        display_name: "KwanPay Demo Café",
        category: "food",
        country: "GH",
        city: "Accra",
        contact_email: "contact@kwanpay.app",
        status: "approved",
        reviewed_at: new Date().toISOString(),
        is_demo: true,
      })
      .select("id")
      .single();
    if (insertError || !inserted) throw new DfnsError("Could not create the demo café", 500);
    businessId = inserted.id;
  }

  const sponsor = await ensureSponsor(admin);
  let walletId: string | null = (existing?.receiving_wallet_id as string | null) ?? null;
  let address: string | null = null;
  if (walletId) {
    const w = await dfnsGet(`/wallets/${walletId}`);
    address = typeof w.address === "string" ? w.address : null;
  } else {
    const w = await createWallet(admin, "demo", businessId!, {
      name: "kwanpay-demo-cafe",
      externalId: "kwanpay-demo-cafe",
    });
    walletId = String(w.id);
    address = typeof w.address === "string" ? w.address : null;
    if (!address) {
      const fresh = await dfnsGet(`/wallets/${walletId}`);
      address = typeof fresh.address === "string" ? fresh.address : null;
    }
  }
  if (!walletId || !address) throw new DfnsError("DFNS has not assigned the demo café an address yet", 502);

  let txHash: string | null = null;
  const onChain = await horizonAccount(address);
  if (!onChain) {
    const party = { walletId, address };
    const opened = await withSponsoredActivation(admin, sponsor.address, "business", String(businessId), () =>
      sponsoredActivation({ walletId: sponsor.provider_wallet_id, address: sponsor.address }, party));
    if ("paused" in opened) throw new DfnsError(opened.paused, 503);
    txHash = opened.result;
  }
  const { error } = await admin.rpc("set_business_receiving_wallet", {
    p_business_id: businessId,
    p_wallet_id: walletId,
    p_address: address,
    p_activation_tx_hash: txHash,
  });
  if (error) throw new DfnsError("Demo café wallet created but could not be saved", 500);
  return { id: String(businessId), address };
}

// A payment code from the demo café for the signed-in tester: their open
// one if they have it, otherwise a new one for something on the menu.
async function demoPayment(req: Request) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  try {
    await ensureDemoBusiness(admin);
    const [item, price] = DEMO_MENU[Math.floor(Math.random() * DEMO_MENU.length)];
    const { data, error } = await admin.rpc("create_demo_payment_request", {
      p_payer: user.id,
      p_amount: price,
      p_description: item,
    });
    const request = Array.isArray(data) ? data[0] : data;
    if (error || !request?.reference) {
      console.error("demo payment request failed:", error);
      return json({ error: "The demo café isn't ready just now. Try again in a moment." }, 503);
    }
    return json({ reference: request.reference, amount: Number(request.amount), description: request.description });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

// The signed-in tester asks for their one-time test dollars. Safe to repeat.
async function claimTestMoney(req: Request) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const { data: wallet } = await admin
    .from("user_stellar_wallets")
    .select("address, activated_at")
    .eq("user_id", user.id)
    .maybeSingle();
  if (!wallet?.address || !wallet.activated_at) {
    return json({ error: "Set up your wallet first" }, 409);
  }

  const grant = await grantTestMoney(admin, user.id, wallet.address);
  if (grant.granted) return json(grant);
  if (grant.reason === "already") return json({ granted: false, already: true });
  if (grant.reason === "off") return json({ error: "Free test money is turned off right now" }, 409);
  return json({ error: "We couldn't send test money just now. Try again in a moment." }, 503);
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
      const opened = await withSponsoredActivation(admin, sponsor.address, "user", user.id, () =>
        sponsoredActivation(
          { walletId: sponsor.provider_wallet_id, address: sponsor.address },
          { walletId: wallet.provider_wallet_id, address: wallet.address! },
        ));
      if ("paused" in opened) return json({ error: opened.paused }, 503);
      txHash = opened.result;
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
    // A brand-new wallet gets its beta test money straight away. Best
    // effort: if it fails, the app's Test money card can ask again.
    const testMoney = txHash ? await grantTestMoney(admin, user.id, wallet.address) : null;
    return json({ wallet: saved, activated: true, testMoney });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

// Raised by claim_payment_request too, word for word.
const WALLET_ON_HOLD =
  "Your wallet is on hold, so you can't send or pay right now. Contact KwanPay for help.";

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

  // The payment may have been started before the wallet was put on hold.
  const { data: held, error: holdError } = await admin.rpc("wallet_is_held", { p_wallet_id: user.id });
  if (holdError) {
    console.error("hold check failed:", holdError);
    return json({ error: "We couldn't start this payment. Try again in a moment." }, 503);
  }
  if (held) return json({ error: WALLET_ON_HOLD }, 409);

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

// Gives the caller's approved business a receiving wallet: a DFNS wallet
// opened on Stellar with a USDC trustline, reserves paid by the sponsor.
// Runs only for the business owner, only once approved, only when the
// business brought no key of its own. Safe to repeat.
async function ensureBusinessWallet(req: Request) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const { data: business } = await admin
    .from("businesses")
    .select("id, status, stellar_receiving_key, receiving_wallet_id")
    .eq("owner_id", user.id)
    .maybeSingle();
  if (!business) return json({ error: "Register your business first" }, 404);
  if (business.status !== "approved") return json({ error: "Your business is not approved yet" }, 409);
  if (business.stellar_receiving_key) {
    return json({ address: business.stellar_receiving_key, created: false });
  }

  try {
    const sponsor = await ensureSponsor(admin);
    let walletId = business.receiving_wallet_id as string | null;
    let address: string | null = null;
    if (walletId) {
      const w = await dfnsGet(`/wallets/${walletId}`);
      address = typeof w.address === "string" ? w.address : null;
    } else {
      const w = await createWallet(admin, "business", String(business.id), {
        name: `kwanpay-business-${String(business.id).slice(0, 8)}`,
        externalId: `business-${business.id}`,
      });
      walletId = String(w.id);
      address = typeof w.address === "string" ? w.address : null;
      if (!address) {
        const fresh = await dfnsGet(`/wallets/${walletId}`);
        address = typeof fresh.address === "string" ? fresh.address : null;
      }
    }
    if (!walletId || !address) return json({ error: "DFNS has not assigned an address yet" }, 502);

    let txHash: string | null = null;
    const onChain = await horizonAccount(address);
    if (!onChain) {
      const party = { walletId, address };
      const opened = await withSponsoredActivation(admin, sponsor.address, "business", String(business.id), () =>
        sponsoredActivation(
          { walletId: sponsor.provider_wallet_id, address: sponsor.address },
          party,
        ));
      if ("paused" in opened) return json({ error: opened.paused }, 503);
      txHash = opened.result;
    } else if (!hasUsdcTrustline(onChain)) {
      return json({ error: "Receiving account exists without a USDC trustline" }, 409);
    }

    const { error } = await admin.rpc("set_business_receiving_wallet", {
      p_business_id: business.id,
      p_wallet_id: walletId,
      p_address: address,
      p_activation_tx_hash: txHash,
    });
    if (error) return json({ error: "Receiving wallet created but could not be saved" }, 500);
    return json({ address, created: true, activationTxHash: txHash });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

// Pays a business's payment request (from its QR code) from the signed-in
// traveler's DFNS wallet, checks the payment on Horizon, then marks the
// request paid. Amount, destination and memo all come from the request
// record. Safe to repeat: an earlier payment with the request's memo is
// found and verified instead of paying again.
async function payRequest(req: Request, body: Record<string, unknown>) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const reference = String(body.reference ?? "").trim().toUpperCase();
  if (!/^KWP-REQ-[A-F0-9]{16}$/.test(reference)) return json({ error: "Invalid request code" }, 400);

  const { data: request } = await admin
    .from("payment_requests")
    .select("reference, business_id, amount, destination, memo_hash, status, expires_at, paid_tx_hash, paid_by")
    .eq("reference", reference)
    .maybeSingle();
  if (!request) return json({ error: "Payment request not found" }, 404);
  if (request.status === "paid") {
    // paidByYou lets the app show a retry after a lost answer as success,
    // without claiming someone else's payment.
    const paidByYou = request.paid_by === user.id;
    return json({
      error: "This request has already been paid",
      txHash: paidByYou ? request.paid_tx_hash : null,
      paidByYou,
    }, 409);
  }
  if (request.status !== "open") return json({ error: "This request was cancelled" }, 409);
  if (new Date(request.expires_at).getTime() <= Date.now()) return json({ error: "This request has expired" }, 409);

  const { data: business } = await admin
    .from("businesses")
    .select("status, display_name, stellar_receiving_key")
    .eq("id", request.business_id)
    .maybeSingle();
  if (business?.status !== "approved") return json({ error: "This business is not accepting payments" }, 409);
  if (business.stellar_receiving_key !== request.destination) {
    return json({ error: "This request no longer matches the business's account" }, 409);
  }

  const { data: wallet } = await admin
    .from("user_stellar_wallets")
    .select("provider_wallet_id, address, activated_at")
    .eq("user_id", user.id)
    .maybeSingle();
  if (!wallet?.address || !wallet.activated_at) {
    return json({ error: "Open your recoverable wallet on Stellar first" }, 409);
  }
  if (wallet.address === request.destination) return json({ error: "You cannot pay your own request" }, 409);

  const amount = Number(request.amount);
  const memoHex = Buffer.from(String(request.memo_hash), "base64").toString("hex");
  if (memoHex !== await memoHashHex(reference)) return json({ error: "Request memo is inconsistent" }, 500);

  // Reserve the request for this payer before any money moves, so two
  // people (or two devices) can't both pay it. The same payer may retry.
  const { error: claimError } = await admin.rpc("claim_payment_request", {
    p_reference: reference,
    p_payer: user.id,
    p_lease_seconds: 120,
  });
  if (claimError) {
    const known = [
      WALLET_ON_HOLD,
      "Someone is already paying this request. Try again in a moment.",
      "This request has already been paid",
      "This request was cancelled",
      "This request has expired",
    ];
    const message = known.find((m) => claimError.message.includes(m));
    if (!message) console.error("pay-request claim failed:", claimError);
    return json({ error: message ?? "We couldn't start this payment. Try again in a moment." }, 409);
  }
  // Only for when the payment certainly did not start; otherwise the
  // reservation simply lapses, so nobody can pay while a payment may land.
  const release = () => admin.rpc("release_payment_request_claim", { p_reference: reference, p_payer: user.id });

  try {
    let txHash = await findPaymentByMemo(wallet.address, memoHex);
    if (!txHash) {
      const account = await horizonAccount(wallet.address);
      if (!account) {
        await release();
        return json({ error: "Your wallet is not on Stellar" }, 409);
      }
      if (usdcBalance(account) < amount) {
        await release();
        return json({ error: `Your wallet has ${usdcBalance(account).toFixed(2)} test dollars, not enough for this payment` }, 409);
      }
      const sponsor = await ensureSponsor(admin);
      txHash = await sponsoredUsdcPaymentWithMemo(
        { walletId: sponsor.provider_wallet_id, address: sponsor.address },
        { walletId: wallet.provider_wallet_id, address: wallet.address },
        request.destination,
        amount.toFixed(2),
        memoHex,
      );
    }

    await verifyUsdcPayment(txHash, memoHex, wallet.address, request.destination, amount);
    const { error } = await admin.rpc("mark_payment_request_paid", {
      p_reference: reference,
      p_tx_hash: txHash,
      p_payer: user.id,
      p_from: wallet.address,
    });
    if (error) {
      console.error("pay-request paid but not recorded:", reference, txHash, error);
      return json({ error: "Your payment was sent. We're still confirming it; check Activity shortly.", txHash, sent: true }, 500);
    }
    return json({
      txHash,
      reference,
      amount,
      businessName: business.display_name,
      status: "paid",
    });
  } catch (error) {
    return json(describeAny(error), 502);
  }
}

const lookOnStellar: Look = {
  find: async (source, reference) => findPaymentByMemo(source, await memoHashHex(reference)),
  verify: async (txHash, t) => {
    await verifyUsdcPayment(txHash, await memoHashHex(t.reference), t.source, t.destination, Number(t.amount));
  },
};

// Sends USDC from the signed-in user's wallet to another user's, by tag.
async function sendToTag(req: Request, body: Record<string, unknown>) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);
  if (typeof body.reference !== "string" || typeof body.tag !== "string" || typeof body.amount !== "number") {
    return json({ error: "This payment is missing some details. Start again." }, 400);
  }

  // KwanPay pays the network fee, so one person can't use it up.
  const { data: limit, error: limitError } = await admin.rpc("rate_limit_hit", {
    p_key: `send-to-tag:${user.id}`,
    p_limit: 30,
    p_window_seconds: 600,
  });
  if (limitError) {
    console.error("send-to-tag limit failed:", limitError);
    return json({ error: "We couldn't start this payment. Try again in a moment." }, 503);
  }
  if (limit?.[0]?.limited) return json({ error: "That's a lot of payments at once. Wait a few minutes." }, 429);

  const { data, error } = await admin.rpc("start_person_transfer", {
    p_sender: user.id,
    p_tag: body.tag,
    p_amount: body.amount,
    p_reference: body.reference,
    p_note: typeof body.note === "string" ? body.note : null,
    p_request_id: typeof body.requestId === "string" ? body.requestId : null,
  });
  if (error) {
    // P0001 is the function's own plain-language refusal.
    if (error.code === "P0001") return json({ error: error.message }, 409);
    console.error("start_person_transfer failed:", error);
    return json({ error: "We couldn't start this payment. Try again in a moment." }, 500);
  }
  const { transfer, may_send: maySend } = data[0] as { transfer: PersonTransfer; may_send: boolean };
  const { reference } = transfer;
  if (transfer.status === "sent") return json({ status: "sent", reference });
  if (transfer.status === "failed") {
    return json({ error: "That payment didn't go through. No money moved. Start again.", status: "failed" }, 409);
  }

  const rpc = (name: string, args: Record<string, unknown>) => admin.rpc(name, args);
  const checking = () => json({ status: "checking", reference });
  const refuse = async (message: string) => {
    const { error: failError } = await admin.rpc("fail_person_transfer", { p_reference: reference });
    if (failError) console.error("transfer not marked failed:", reference, failError);
    return json({ error: message, status: "failed" }, 409);
  };

  try {
    // A retry after a lost answer: the first try may have landed.
    if (await completeIfSent(rpc, lookOnStellar, transfer)) return json({ status: "sent", reference });
  } catch (failure) {
    console.error("send-to-tag first look failed:", reference, failure);
    return checking();
  }
  if (!maySend) return checking();

  let txHash: string;
  try {
    const { data: wallet } = await admin
      .from("user_stellar_wallets")
      .select("provider_wallet_id, address")
      .eq("user_id", user.id)
      .single();
    const account = wallet?.address === transfer.source ? await horizonAccount(transfer.source) : null;
    if (!account) return await refuse("Your wallet isn't ready yet. Try again in a moment.");
    const available = usdcBalance(account);
    if (available < Number(transfer.amount)) {
      return await refuse(`You have ${available.toFixed(2)} USDC, not enough for this.`);
    }
    const sponsor = await ensureSponsor(admin);
    txHash = await sponsoredUsdcPayment(
      { walletId: sponsor.provider_wallet_id, address: sponsor.address },
      { walletId: wallet!.provider_wallet_id, address: transfer.source },
      transfer.destination,
      Number(transfer.amount).toFixed(2),
      reference,
    );
  } catch (failure) {
    console.error("send-to-tag failed:", reference, failure);
    if (certainlyNotSent(failure)) {
      return await refuse("That didn't go through. No money moved. Try again in a moment.");
    }
    // It may still land. The payment worker settles it either way.
    return checking();
  }

  try {
    await completeIfSent(rpc, lookOnStellar, transfer, txHash);
    return json({ status: "sent", reference });
  } catch (failure) {
    console.error("send-to-tag sent but not recorded:", reference, txHash, failure);
    return checking();
  }
}

// For a business owner's open request: looks on Stellar for a payment to
// the business's account carrying the request's memo, sent from any wallet
// (KwanPay or not). If one is there and checks out (Circle USDC, right
// amount, before the request expired), marks the request paid. A payment
// from a KwanPay user's wallet also lands in that user's activity.
async function checkRequest(req: Request, body: Record<string, unknown>) {
  const { user, admin } = await signedInUser(req);
  if (!user) return json({ error: "Sign in to KwanPay first" }, 401);

  const reference = String(body.reference ?? "").trim().toUpperCase();
  if (!/^KWP-REQ-[A-F0-9]{16}$/.test(reference)) return json({ error: "Invalid request code" }, 400);

  const { data: request } = await admin
    .from("payment_requests")
    .select("id, reference, business_id, amount, destination, memo_hash, status, expires_at, paid_tx_hash")
    .eq("reference", reference)
    .maybeSingle();
  if (!request) return json({ error: "Payment request not found" }, 404);
  const { data: business } = await admin
    .from("businesses")
    .select("owner_id")
    .eq("id", request.business_id)
    .maybeSingle();
  if (business?.owner_id !== user.id) return json({ error: "Payment request not found" }, 404);
  if (request.status === "paid") {
    return json({ status: request.status, txHash: request.paid_tx_hash ?? null });
  }

  try {
    const check = await checkRequestOnStellar(admin, request);
    if (check.outcome === "paid") {
      return json({ status: "paid", txHash: check.txHash, from: check.from, kwanpayPayer: check.kwanpayPayer });
    }
    if (check.outcome === "not-recorded") {
      return json({ error: "A payment arrived but couldn't be recorded yet. Try again in a moment." }, 500);
    }
    return json({ status: check.status, unmatched: check.unmatched });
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

  if (action === "health") return health(req);
  if (action === "ensure-wallet") return ensureWallet(req);
  if (action === "setup-sponsor") return setupSponsor(req);
  if (action === "activate-wallet") return activateWallet(req);
  if (action === "pay-usdc") return payUsdc(req, body);
  if (action === "record-phone-retirement") return recordPhoneRetirement(req, body);
  if (action === "ensure-business-wallet") return ensureBusinessWallet(req);
  if (action === "pay-request") return payRequest(req, body);
  if (action === "check-request") return checkRequest(req, body);
  if (action === "send-to-tag") return sendToTag(req, body);
  if (action === "claim-test-money") return claimTestMoney(req);
  if (action === "demo-payment") return demoPayment(req);
  return json({ error: "Unknown action" }, 400);
});
