import type { SupabaseClient } from "@supabase/supabase-js";
import { z } from "zod";

/** The checks run every ten minutes; past this, they have stopped. */
const CHECKS_OVERDUE_MINUTES = 45;

/**
 * Problems with one person's money, not with KwanPay itself. They alert
 * phones and show in admin, but the outside check doesn't email about them.
 */
const ABOUT_ONE_PAYMENT = ["payment_stuck", "transfer_waiting"];

/**
 * Signs of someone looking for a way in. KwanPay is still working, and a
 * stranger must not be able to make the outside check call it down, so
 * these have an outside check of their own (/api/health/security).
 */
const THREATS = ["probing", "blocked_account", "password_guessing", "admin_guessing", "sign_up_jump"];

/**
 * Few or no new wallets to give out. Everyone who has one can still pay,
 * and fake sign-ups must not be able to make KwanPay look down.
 */
const NEW_WALLETS = ["wallets_low", "wallets_full", "wallets_today"];

const NOT_AN_OUTAGE = [...ABOUT_ONE_PAYMENT, ...THREATS, ...NEW_WALLETS];

export const MONITOR_LABELS: Record<string, string> = {
  wallet_service: "Wallet service",
  payment_network: "Payment network",
  sponsor_balance: "Fee account",
  security_logs: "Break-in check",
};

export type SystemMonitor = {
  name: string;
  ok: boolean;
  detail: string;
  checked_at: string;
};

export type SystemAlert = {
  id: string;
  kind: string;
  title: string;
  body: string;
  opened_at: string;
  resolved_at: string | null;
};

export type AlertRecipient = { email: string; phones: number };

export const alertRecipientSchema = z
  .object({ email: z.string().trim().email("Enter a valid email.").max(254), on: z.boolean() })
  .strict();

/** True when no outside check has reported lately, so nothing is watching. */
export function checksStopped(monitors: Pick<SystemMonitor, "checked_at">[], now = new Date()): boolean {
  const latest = Math.max(...monitors.map((m) => new Date(m.checked_at).getTime()), 0);
  return now.getTime() - latest > CHECKS_OVERDUE_MINUTES * 60_000;
}

/** The line across the top of every admin page, or null when all is well. */
export function alertBanner(
  open: Pick<SystemAlert, "title">[],
  monitors: Pick<SystemMonitor, "checked_at">[],
  now = new Date(),
): string | null {
  if (open.length === 1) return `${open[0].title}.`;
  if (open.length > 1) return `${open.length} problems need you. The latest: ${open[0].title.toLowerCase()}.`;
  return checksStopped(monitors, now) ? "KwanPay has stopped checking itself for problems." : null;
}

/** What the outside check asks: is KwanPay itself working and being watched? */
export function isHealthy(
  open: Pick<SystemAlert, "kind">[],
  monitors: Pick<SystemMonitor, "checked_at">[],
  now = new Date(),
): boolean {
  return !checksStopped(monitors, now) && open.every((a) => NOT_AN_OUTAGE.includes(a.kind));
}

/** True when nobody seems to be looking for a way in. */
export function isQuiet(open: Pick<SystemAlert, "kind">[]): boolean {
  return !open.some((a) => THREATS.includes(a.kind));
}

function must<T>(result: { data: T; error: unknown }): T {
  if (result.error) throw result.error;
  return result.data;
}

export async function loadStatus(supabase: SupabaseClient) {
  const [open, monitors] = await Promise.all([
    supabase
      .from("system_alerts")
      .select("id, kind, title, body, opened_at, resolved_at")
      .is("resolved_at", null)
      .order("opened_at", { ascending: false }),
    supabase.from("system_monitors").select("name, ok, detail, checked_at").order("name"),
  ]);
  return { open: must(open) as SystemAlert[], monitors: must(monitors) as SystemMonitor[] };
}

export async function loadAlertsPage(supabase: SupabaseClient) {
  const [status, past, recipients] = await Promise.all([
    loadStatus(supabase),
    supabase
      .from("system_alerts")
      .select("id, kind, title, body, opened_at, resolved_at")
      .not("resolved_at", "is", null)
      .order("opened_at", { ascending: false })
      .limit(30),
    supabase.rpc("admin_list_alert_recipients"),
  ]);
  return {
    ...status,
    past: must(past) as SystemAlert[],
    recipients: (must(recipients) ?? []) as AlertRecipient[],
  };
}
