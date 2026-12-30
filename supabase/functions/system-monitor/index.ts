// Tests what KwanPay depends on and the database can't see: the wallet
// service (DFNS), the payment network (Horizon), the account that pays
// fees, and the request logs, for signs of a break-in. Called only by the
// database, every ten minutes; what it finds is turned into alerts there
// (see migrations problem_alerts and threat_alerts).
//
// Creates nothing and moves no money. Deployed with verify_jwt off: callers
// prove themselves with the x-worker-secret header, as for payment-worker.

import { createClient } from "jsr:@supabase/supabase-js@2.119.2";
import { DfnsError, dfnsGet, userActionToken } from "../_shared/dfns.ts";
import { type Finding, watchLogs } from "../_shared/log-watch.ts";
import { TESTNET } from "../_shared/stellar-read.ts";

type Result = { name: string; ok: boolean; detail: string };

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

/// Alert when the fee account can spend less than this (test XLM).
function lowBalance() {
  const value = Number(Deno.env.get("SPONSOR_LOW_XLM") ?? "1000");
  return Number.isFinite(value) && value > 0 ? value : 1000;
}

function within<T>(ms: number, work: Promise<T>): Promise<T> {
  let timer: ReturnType<typeof setTimeout>;
  const late = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error("No answer in time")), ms);
  });
  return Promise.race([work, late]).finally(() => clearTimeout(timer));
}

/// A read, then a signature for a request that is never sent: paying needs
/// both, and a lapsed plan or key can break either.
async function walletService(): Promise<Result> {
  try {
    await within(20_000, (async () => {
      await dfnsGet("/wallets?limit=1");
      await userActionToken("POST", "/wallets", JSON.stringify({ network: TESTNET.dfnsNetwork }));
    })());
    return { name: "wallet_service", ok: true, detail: "" };
  } catch (error) {
    console.error("wallet service check failed:", error);
    // Only the status: provider messages can carry internal details.
    const status = error instanceof DfnsError ? error.status : undefined;
    return { name: "wallet_service", ok: false, detail: status ? `It answered with error ${status}.` : "It didn't answer." };
  }
}

export function spendable(account: Record<string, unknown>): number {
  const balances = Array.isArray(account.balances) ? account.balances as Record<string, unknown>[] : [];
  const native = Number(balances.find((b) => b.asset_type === "native")?.balance ?? 0);
  const entries = Number(account.subentry_count ?? 0) +
    Number(account.num_sponsoring ?? 0) - Number(account.num_sponsored ?? 0);
  return native - (2 + entries) * 0.5;
}

/// Reading the fee account also shows whether the network answers.
async function networkAndFees(address: string | null): Promise<Result[]> {
  try {
    const res = await fetch(address ? `${TESTNET.horizon}/accounts/${address}` : TESTNET.horizon, {
      signal: AbortSignal.timeout(15_000),
    });
    const results: Result[] = [];
    if (res.ok || res.status === 404) {
      results.push({ name: "payment_network", ok: true, detail: "" });
    } else {
      await res.body?.cancel();
      return [{ name: "payment_network", ok: false, detail: `It answered with error ${res.status}.` }];
    }
    if (address) {
      const left = res.ok ? spendable(await res.json()) : 0;
      results.push({ name: "sponsor_balance", ok: left >= lowBalance(), detail: `${Math.floor(left)} left.` });
    }
    return results;
  } catch (error) {
    console.error("payment network check failed:", error instanceof Error ? error.name : "error");
    return [{ name: "payment_network", ok: false, detail: "It didn't answer." }];
  }
}

/// Null when no key for the logs has been set: nothing to report yet.
async function logs(): Promise<{ result: Result; findings: Finding[] } | null> {
  const token = Deno.env.get("KWANPAY_LOGS_TOKEN")?.trim();
  if (!token) return null;
  try {
    const ref = new URL(Deno.env.get("SUPABASE_URL")!).hostname.split(".")[0];
    return { result: { name: "security_logs", ok: true, detail: "" }, findings: await watchLogs(ref, token) };
  } catch (error) {
    const message = error instanceof Error && error.message.startsWith("The log service")
      ? error.message : "The log service didn't answer.";
    console.error("log check failed:", message);
    return { result: { name: "security_logs", ok: false, detail: message }, findings: [] };
  }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: allowed, error } = await admin.rpc("check_worker_secret", {
    p_secret: req.headers.get("x-worker-secret") ?? "",
  });
  if (error || allowed !== true) return json({ error: "Not allowed" }, 401);

  const { data: sponsor } = await admin
    .from("stellar_sponsor_wallets")
    .select("address")
    .eq("network", TESTNET.dfnsNetwork)
    .maybeSingle();
  const [wallet, network, watched] = await Promise.all([
    walletService(),
    networkAndFees(sponsor?.address ?? null),
    logs(),
  ]);
  const results = [wallet, ...network, ...(watched ? [watched.result] : [])];

  const { error: saveError } = await admin.rpc("record_monitor_results", { p_results: results });
  if (saveError) {
    console.error("results not saved:", saveError);
    return json({ error: "Results could not be saved" }, 500);
  }
  if (watched?.findings.length) {
    const { error: threatError } = await admin.rpc("record_threats", { p_findings: watched.findings });
    if (threatError) {
      console.error("threats not saved:", threatError);
      return json({ error: "Threats could not be saved" }, 500);
    }
  }
  return json({ results });
});
