// Background work for payments. Called only by the database: every minute
// when there is something to do, and straight after a notification is
// written (see migration payment_notifications).
//
// 1. Looks on Stellar for payments to open requests, so a payment is
//    recorded even when nobody has the code on screen.
// 2. Settles sends between people whose answer was lost: sent if the
//    network has them, failed if it doesn't.
// 3. Sends unsent notifications to people's phones through Firebase.
//
// Deployed with verify_jwt off: callers prove themselves with the
// x-worker-secret header, which only the database holds (Vault).

import { createClient } from "jsr:@supabase/supabase-js@2.119.2";
import { type CheckableRequest, checkRequestOnStellar } from "../_shared/request-check.ts";
import { memoHashHex, paymentsWithMemo, recentTransactions, verifyUsdcPayment } from "../_shared/stellar-read.ts";
import { type PersonTransfer, settleOldTransfers } from "../_shared/person-transfer.ts";
import { firebaseAccessToken, firebaseAccount, type PushMessage, sendPush } from "../_shared/fcm.ts";

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const adminClient = () =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
type Admin = ReturnType<typeof adminClient>;

async function checkPayments(admin: Admin) {
  const { data, error } = await admin.rpc("claim_requests_to_check", { p_limit: 40 });
  if (error) {
    console.error("claim_requests_to_check failed:", error);
    return { checked: 0, paid: 0 };
  }
  // One look at each business's account covers all its open codes.
  const byAccount = Map.groupBy((data ?? []) as CheckableRequest[], (r) => r.destination);
  let checked = 0, paid = 0;
  for (const [destination, requests] of byAccount) {
    try {
      const recent = await recentTransactions(destination);
      for (const request of requests) {
        const result = await checkRequestOnStellar(admin, request, recent);
        checked++;
        if (result.outcome === "paid") paid++;
      }
    } catch (failure) {
      // One account failing must not stop the others; next minute retries.
      console.error("background check failed:", failure instanceof Error ? failure.message : "error");
    }
  }
  return { checked, paid };
}

async function settleTransfers(admin: Admin) {
  const { data, error } = await admin.rpc("person_transfers_due");
  if (error) {
    console.error("person_transfers_due failed:", error);
    return;
  }
  await settleOldTransfers((name, args) => admin.rpc(name, args), {
    find: async (source, reference) => {
      const memo = await memoHashHex(reference);
      const [tx] = paymentsWithMemo(await recentTransactions(source), memo);
      return tx ? String(tx.hash) : null;
    },
    verify: async (txHash, t) => {
      await verifyUsdcPayment(txHash, await memoHashHex(t.reference), t.source, t.destination, Number(t.amount));
    },
  }, (data ?? []) as PersonTransfer[]);
}

async function sendNotifications(admin: Admin) {
  const account = firebaseAccount();
  if (!account) return { sent: 0, firebase: "not configured" };

  const { data, error } = await admin.rpc("claim_unsent_notifications", { p_limit: 50 });
  if (error) {
    console.error("claim_unsent_notifications failed:", error);
    return { sent: 0 };
  }
  const waiting = (data ?? []) as (PushMessage & { user_id: string; created_at: string })[];
  if (!waiting.length) return { sent: 0 };

  const { data: devices } = await admin
    .from("device_tokens")
    .select("token, user_id, created_at")
    .in("user_id", [...new Set(waiting.map((n) => n.user_id))]);
  const accessToken = await firebaseAccessToken(account);

  let sent = 0;
  await Promise.all(waiting.map(async (n) => {
    // Only phones that belonged to this person when it happened.
    const phones = (devices ?? []).filter((d) =>
      d.user_id === n.user_id && new Date(d.created_at) <= new Date(n.created_at)
    );
    const results = await Promise.all(phones.map(async (d) => {
      const result = await sendPush(account, accessToken, d.token, n);
      if (result === "gone") await admin.from("device_tokens").delete().eq("token", d.token);
      return result;
    }));
    if (!results.includes("sent")) return; // Retried when the claim lapses.
    sent++;
    const { error: saveError } = await admin
      .from("notifications")
      .update({ pushed_at: new Date().toISOString() })
      .eq("id", n.id);
    if (saveError) console.error("notification sent but not marked:", n.id, saveError);
  }));
  return { sent };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const admin = adminClient();
  const { data: allowed, error } = await admin.rpc("check_worker_secret", {
    p_secret: req.headers.get("x-worker-secret") ?? "",
  });
  if (error || allowed !== true) return json({ error: "Not allowed" }, 401);

  // Payments first: what they record is then sent in the same run.
  const payments = await checkPayments(admin);
  await settleTransfers(admin);
  try {
    return json({ ...payments, ...await sendNotifications(admin) });
  } catch (failure) {
    console.error("sending notifications failed:", failure instanceof Error ? failure.message : "error");
    return json({ ...payments, sent: 0, error: "Notifications could not be sent" }, 502);
  }
});
