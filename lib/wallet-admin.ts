import type { SupabaseClient } from "@supabase/supabase-js";
import { z } from "zod";

/** How far back one wallet's page looks. */
export const WALLET_HISTORY_LIMIT = 100;

/** The check runs every 24 hours; past this, it has stopped running. */
const CHECK_OVERDUE_HOURS = 36;

export type WalletSummary = {
  id: string;
  wallet_id: string;
  full_name: string | null;
  email: string | null;
  created_at: string;
  on_hold: boolean;
};

export type LedgerProblem = {
  problem: string;
  subject: string;
  cached: number | null;
  ledger: number | null;
};

export type LedgerCheck = {
  id: number;
  checked_at: string;
  checked_by: string | null;
  problem_count: number;
  problems: LedgerProblem[];
};

export type WalletTransaction = {
  id: string;
  type: string;
  amount: number;
  currency: string;
  status: string;
  description: string | null;
  reference: string | null;
  provider: string | null;
  provider_reference: string | null;
  created_at: string;
};

export type WalletLedgerEntry = {
  id: number;
  amount: number;
  currency: string;
  created_at: string;
  kind: string;
  reference: string;
  memo: string | null;
};

export type WalletAdminEvent = {
  id: number;
  admin_name: string;
  action: "hold" | "release";
  reason: string;
  created_at: string;
};

export type WalletDetail = {
  id: string;
  wallet_id: string;
  created_at: string;
  full_name: string | null;
  email: string | null;
  tier: string;
  business: { display_name: string; status: string } | null;
  balances: { currency: string; available: number }[];
  /** The digital-dollar account, which the ledger does not cover. */
  address: string | null;
  /** What that account holds now; null if there is none or it can't be read. */
  digitalDollars: number | null;
  hold: { reason: string; placed_at: string } | null;
  transactions: WalletTransaction[];
  entries: WalletLedgerEntry[];
  events: WalletAdminEvent[];
};

export const walletSearchSchema = z.object({ query: z.string().trim().max(200) }).strict();

export const walletHoldSchema = z
  .object({
    hold: z.boolean(),
    reason: z
      .string()
      .trim()
      .min(5, "Give a reason of at least 5 characters.")
      .max(500, "Keep the reason under 500 characters."),
  })
  .strict();

export type LedgerAlert = { tone: "problem" | "overdue"; message: string };

/** What every admin page should warn about, if anything. */
export function ledgerAlert(
  latest: Pick<LedgerCheck, "checked_at" | "problem_count"> | null,
  now = new Date(),
): LedgerAlert | null {
  if (latest && latest.problem_count > 0) {
    const n = latest.problem_count;
    return {
      tone: "problem",
      message: `The books don't agree: ${n} ${n === 1 ? "problem" : "problems"} found in the last check.`,
    };
  }
  const hours = latest ? (now.getTime() - new Date(latest.checked_at).getTime()) / 3_600_000 : Infinity;
  if (hours > CHECK_OVERDUE_HOURS) {
    return { tone: "overdue", message: "The nightly check of the books has stopped running." };
  }
  return null;
}

/** "GHS 1,234.50", with a minus for money out. */
export function walletMoney(amount: number, currency: string): string {
  const code = currency.toUpperCase() === "USDC" ? "USD" : currency.toUpperCase();
  const digits = Math.abs(amount).toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  return `${amount < 0 ? "- " : ""}${code} ${digits}`;
}

const OUTGOING = ["Send", "Payment", "Withdrawal", "Convert Out", "Exchange"];

/** A transaction's amount, signed by the way the money went. */
export function signedAmount(tx: Pick<WalletTransaction, "type" | "amount">): number {
  return OUTGOING.includes(tx.type) ? -Math.abs(tx.amount) : Math.abs(tx.amount);
}

/** Ghana time, the same for every admin wherever they are. */
export function adminDateTime(value: string): string {
  return new Date(value).toLocaleString("en-GB", {
    day: "numeric",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    timeZone: "UTC",
  });
}

const HORIZON = "https://horizon-testnet.stellar.org";
const USDC_ISSUER = "GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5";

type AccountBalance = { asset_code?: string; asset_issuer?: string; balance?: string };

/** The digital dollars in an account's list of balances. */
export function digitalDollarBalance(balances: AccountBalance[]): number {
  const match = balances.find((b) => b.asset_code === "USDC" && b.asset_issuer === USDC_ISSUER);
  return match ? Number(match.balance) : 0;
}

/** Asked live, and never in the way of the page if the network is down. */
async function readDigitalDollars(address: string): Promise<number | null> {
  try {
    const response = await fetch(`${HORIZON}/accounts/${address}`, {
      cache: "no-store",
      signal: AbortSignal.timeout(5000),
    });
    if (response.status === 404) return 0;
    if (!response.ok) throw new Error(`Horizon returned ${response.status}`);
    return digitalDollarBalance((await response.json()).balances ?? []);
  } catch (error) {
    console.error("DIGITAL DOLLAR BALANCE ERROR:", error);
    return null;
  }
}

function must<T>(result: { data: T; error: unknown }): T {
  if (result.error) throw result.error;
  return result.data;
}

export async function findWallets(supabase: SupabaseClient, query: string): Promise<WalletSummary[]> {
  return (must(await supabase.rpc("admin_find_wallets", { p_query: query })) ?? []) as WalletSummary[];
}

export async function latestLedgerCheck(supabase: SupabaseClient): Promise<LedgerCheck | null> {
  return must(
    await supabase
      .from("ledger_checks")
      .select("id, checked_at, checked_by, problem_count, problems")
      .order("checked_at", { ascending: false })
      .limit(1)
      .maybeSingle(),
  ) as LedgerCheck | null;
}

/** Everything one wallet's page shows, or null if there is no such wallet. */
export async function loadWallet(supabase: SupabaseClient, id: string): Promise<WalletDetail | null> {
  const wallet = must(
    await supabase.from("wallets").select("id, wallet_id, created_at").eq("id", id).maybeSingle(),
  );
  if (!wallet) return null;

  const [profile, kyc, tiers, business, balances, chain, hold, transactions, entries, events] = await Promise.all([
    supabase.from("profiles").select("full_name, email").eq("id", id).maybeSingle(),
    supabase.from("user_kyc").select("tier").eq("user_id", id).maybeSingle(),
    supabase.from("kyc_tiers").select("tier, name"),
    supabase.from("businesses").select("display_name, status").eq("owner_id", id).limit(1).maybeSingle(),
    supabase.from("wallet_balances").select("currency, available").eq("wallet_id", id).order("currency"),
    supabase.from("user_stellar_wallets").select("address").eq("user_id", id).maybeSingle(),
    supabase.from("wallet_holds").select("reason, placed_at").eq("wallet_id", id).maybeSingle(),
    supabase
      .from("transactions")
      .select("id, type, amount, currency, status, description, reference, provider, provider_reference, created_at")
      .eq("wallet_id", id)
      .order("created_at", { ascending: false })
      .limit(WALLET_HISTORY_LIMIT),
    supabase
      .from("ledger_entries")
      .select(
        "id, amount, currency, created_at, ledger_accounts!inner(wallet_id), ledger_journals!inner(kind, reference, memo)",
      )
      .eq("ledger_accounts.wallet_id", id)
      .order("id", { ascending: false })
      .limit(WALLET_HISTORY_LIMIT),
    supabase
      .from("wallet_admin_events")
      .select("id, admin_name, action, reason, created_at")
      .eq("wallet_id", id)
      .order("id", { ascending: false }),
  ]);

  const person = must(profile) as { full_name: string | null; email: string | null } | null;
  const address = (must(chain) as { address: string | null } | null)?.address ?? null;
  const tier = (must(kyc) as { tier: number } | null)?.tier ?? 0;
  return {
    id,
    wallet_id: wallet.wallet_id,
    created_at: wallet.created_at,
    full_name: person?.full_name ?? null,
    email: person?.email ?? null,
    tier: (must(tiers) ?? []).find((t) => t.tier === tier)?.name ?? `Level ${tier}`,
    business: must(business) as WalletDetail["business"],
    balances: (must(balances) ?? []).map((b) => ({ currency: b.currency, available: Number(b.available) })),
    address,
    digitalDollars: address ? await readDigitalDollars(address) : null,
    hold: must(hold) as WalletDetail["hold"],
    transactions: (must(transactions) ?? []).map((t) => ({ ...t, amount: Number(t.amount) })) as WalletTransaction[],
    entries: (must(entries) ?? []).map((e) => {
      const journal = e.ledger_journals as unknown as { kind: string; reference: string; memo: string | null };
      return {
        id: e.id,
        amount: Number(e.amount),
        currency: e.currency,
        created_at: e.created_at,
        ...journal,
      };
    }),
    events: (must(events) ?? []) as WalletAdminEvent[],
  };
}
