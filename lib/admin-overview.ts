import type { SupabaseClient } from "@supabase/supabase-js";

import type { NavCounts } from "./admin-nav";
import { latestLedgerCheck, walletMoney, type LedgerCheck } from "./wallet-admin";
import { loadStatus, type SystemMonitor } from "./system-alerts";

/** The Overview compares this many days with the same number before them. */
export const PERIOD_DAYS = 30;
const DAY_MS = 86_400_000;
const PAGE = 1000;

export type Todo = { key: string; title: string; detail: string; href: string; urgent: boolean };
export type DayCount = { day: string; count: number };
export type WalletPlaces = { used: number; total: number; people_today: number; people_per_day: number };
export type RecentPayment = {
  id: string;
  walletId: string;
  name: string | null;
  description: string | null;
  type: string;
  amount: number;
  currency: string;
  created_at: string;
};

export type Overview = {
  people: { total: number; recent: number };
  businesses: number;
  payments: { recent: number; before: number; perDay: DayCount[]; moved: { currency: string; amount: number }[] };
  leads: { total: number; recent: number };
  todos: Todo[];
  /** Below here only for operators and above: null for everyone else. */
  recentPayments: RecentPayment[] | null;
  monitors: SystemMonitor[] | null;
  ledger: LedgerCheck | null;
  places: WalletPlaces | null;
};

type Paid = { amount: number; currency: string; created_at: string };

/** One entry per Ghana day (UTC), oldest first, ending today, zeros included. */
export function perDay(dates: string[], days: number, now: Date): DayCount[] {
  const counts = new Map<string, number>();
  for (const date of dates) {
    const day = new Date(date).toISOString().slice(0, 10);
    counts.set(day, (counts.get(day) ?? 0) + 1);
  }
  return Array.from({ length: days }, (_, i) => {
    const day = new Date(now.getTime() - (days - 1 - i) * DAY_MS).toISOString().slice(0, 10);
    return { day, count: counts.get(day) ?? 0 };
  });
}

/** The start of the first of [days] Ghana days ending today. */
export function periodStart(days: number, now: Date): Date {
  return new Date(Date.parse(now.toISOString().slice(0, 10)) - (days - 1) * DAY_MS);
}

/** Never adds different currencies together. Largest first. */
export function totals(rows: Paid[]): { currency: string; amount: number }[] {
  const sums = new Map<string, number>();
  for (const row of rows) sums.set(row.currency, (sums.get(row.currency) ?? 0) + Number(row.amount));
  return [...sums].map(([currency, amount]) => ({ currency, amount })).sort((a, b) => b.amount - a.amount);
}

export function compared(now: number, before: number): string {
  if (now === before) return `Same as the ${PERIOD_DAYS} days before`;
  return `${Math.abs(now - before)} ${now > before ? "more" : "fewer"} than the ${PERIOD_DAYS} days before`;
}

const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

/** What an admin should do next, most pressing first. */
export function buildTodos(waiting: NavCounts & { newLeads: number; overdueLeads: number }): Todo[] {
  const all: (Todo & { n: number })[] = [
    {
      n: waiting.alerts, key: "alerts", urgent: true, href: "/admin/alerts",
      title: plural(waiting.alerts, "open alert"),
      detail: "Something in KwanPay needs a look",
    },
    {
      n: waiting.kyc, key: "kyc", urgent: false, href: "/admin/kyc",
      title: `${plural(waiting.kyc, "ID")} to check`,
      detail: "People are waiting for higher limits",
    },
    {
      n: waiting.businesses, key: "businesses", urgent: false, href: "/admin/businesses",
      title: `${plural(waiting.businesses, "business", "businesses")} to review`,
      detail: "They can't take payments until you decide",
    },
    {
      n: waiting.overdueLeads, key: "overdue", urgent: false, href: "/admin/leads",
      title: `${plural(waiting.overdueLeads, "follow-up")} overdue`,
      detail: "You planned to contact them before today",
    },
    {
      n: waiting.feedback, key: "feedback", urgent: false, href: "/admin/feedback",
      title: `${plural(waiting.feedback, "new message")} from testers`,
      detail: "Problems and ideas sent from the app",
    },
    {
      n: waiting.newLeads, key: "leads", urgent: false, href: "/admin/leads",
      title: `${plural(waiting.newLeads, "new lead")} to contact`,
      detail: "Nobody has reached out to them yet",
    },
  ];
  return all.filter((t) => t.n > 0).map(({ key, title, detail, href, urgent }) => ({ key, title, detail, href, urgent }));
}

export function movedText(moved: { currency: string; amount: number }[]): string {
  return moved.length ? walletMoney(moved[0].amount, moved[0].currency) : "None";
}

type Counted = { count: number | null; error: unknown };
function counted(result: Counted): number {
  if (result.error) throw result.error;
  return result.count ?? 0;
}

export async function loadNavCounts(supabase: SupabaseClient): Promise<Omit<NavCounts, "alerts">> {
  const only = { count: "exact", head: true } as const;
  const [kyc, businesses, feedback] = await Promise.all([
    supabase.from("kyc_submissions").select("id", only).eq("status", "pending"),
    supabase.from("businesses").select("id", only).eq("status", "pending"),
    supabase.from("app_feedback").select("id", only).eq("status", "new"),
  ]);
  return { kyc: counted(kyc), businesses: counted(businesses), feedback: counted(feedback) };
}

/** Finished payments and sends since [since]. The database answers 1,000 at a time. */
async function loadPaid(supabase: SupabaseClient, since: Date): Promise<Paid[]> {
  const rows: Paid[] = [];
  for (;;) {
    const { data, error } = await supabase
      .from("transactions")
      .select("amount, currency, created_at")
      .in("type", ["Payment", "Send"])
      .eq("status", "Completed")
      .gte("created_at", since.toISOString())
      .order("created_at", { ascending: false })
      .order("id")
      .range(rows.length, rows.length + PAGE - 1);
    if (error) throw error;
    rows.push(...((data ?? []) as Paid[]));
    if ((data?.length ?? 0) < PAGE) return rows;
  }
}

async function loadRecentPayments(supabase: SupabaseClient): Promise<RecentPayment[]> {
  const { data, error } = await supabase
    .from("transactions")
    .select("id, wallet_id, type, amount, currency, description, created_at")
    .in("type", ["Payment", "Send"])
    .eq("status", "Completed")
    .order("created_at", { ascending: false })
    .limit(6);
  if (error) throw error;
  const rows = data ?? [];
  const names = new Map<string, string | null>();
  if (rows.length) {
    const people = await supabase.from("profiles").select("id, full_name").in("id", [...new Set(rows.map((r) => r.wallet_id))]);
    if (people.error) throw people.error;
    for (const p of people.data ?? []) names.set(p.id, p.full_name);
  }
  return rows.map((r) => ({
    id: r.id,
    walletId: r.wallet_id,
    name: names.get(r.wallet_id) ?? null,
    description: r.description,
    type: r.type,
    amount: Number(r.amount),
    currency: r.currency,
    created_at: r.created_at,
  }));
}

/** Null when it can't be read: a missing number must not hide the page. */
async function loadPlaces(supabase: SupabaseClient): Promise<WalletPlaces | null> {
  const { data, error } = await supabase.rpc("admin_wallet_places").maybeSingle();
  if (error) console.error("WALLET PLACES ERROR:", error);
  return (data as WalletPlaces | null) ?? null;
}

export async function loadOverview(supabase: SupabaseClient, operator: boolean, now = new Date()): Promise<Overview> {
  const only = { count: "exact", head: true } as const;
  const start = periodStart(PERIOD_DAYS, now);
  const before = periodStart(PERIOD_DAYS * 2, now);
  const since = start.toISOString();

  const [people, newPeople, businesses, leads, recentLeads, newLeads, overdueLeads, paid, forOperators] = await Promise.all([
    supabase.from("profiles").select("id", only).then(counted),
    supabase.from("profiles").select("id", only).gte("created_at", since).then(counted),
    supabase.from("businesses").select("id", only).eq("status", "approved").eq("is_demo", false).then(counted),
    supabase.from("leads").select("id", only).is("archived_at", null).then(counted),
    supabase.from("leads").select("id", only).is("archived_at", null).gte("created_at", since).then(counted),
    supabase.from("leads").select("id", only).is("archived_at", null).eq("status", "new").then(counted),
    supabase
      .from("leads")
      .select("id", only)
      .is("archived_at", null)
      .not("status", "in", "(converted,closed_lost)")
      .lt("follow_up_at", now.toISOString())
      .then(counted),
    loadPaid(supabase, before),
    operator
      ? Promise.all([
          loadNavCounts(supabase),
          loadStatus(supabase),
          loadRecentPayments(supabase),
          latestLedgerCheck(supabase),
          loadPlaces(supabase),
        ])
      : null,
  ]);

  const recent = paid.filter((p) => new Date(p.created_at) >= start);
  const [counts, status, recentPayments, ledger, places] = forOperators ?? [null, null, null, null, null];
  return {
    people: { total: people, recent: newPeople },
    businesses,
    payments: {
      recent: recent.length,
      before: paid.length - recent.length,
      perDay: perDay(recent.map((p) => p.created_at), PERIOD_DAYS, now),
      moved: totals(recent),
    },
    leads: { total: leads, recent: recentLeads },
    todos: buildTodos({
      kyc: counts?.kyc ?? 0,
      businesses: counts?.businesses ?? 0,
      feedback: counts?.feedback ?? 0,
      alerts: status?.open.length ?? 0,
      newLeads,
      overdueLeads,
    }),
    recentPayments,
    monitors: status?.monitors ?? null,
    ledger,
    places,
  };
}
