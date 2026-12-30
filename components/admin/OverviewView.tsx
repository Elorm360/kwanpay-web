import { ArrowRight, ChevronRight, CircleAlert, CircleCheck, ReceiptText } from "lucide-react";
import Link from "next/link";

import DailyBars from "@/components/admin/DailyBars";
import { Card, CardTitle, Empty } from "@/components/admin/ui";
import { compared, movedText, PERIOD_DAYS, type Overview } from "@/lib/admin-overview";
import { checksStopped, MONITOR_LABELS } from "@/lib/system-alerts";
import { adminDateTime, walletMoney } from "@/lib/wallet-admin";

export default function OverviewView({ data }: { data: Overview }) {
  const { people, businesses, payments, leads, todos } = data;
  const otherMoney = payments.moved.slice(1).map((m) => walletMoney(m.amount, m.currency)).join(", ");
  return (
    <div className="grid grid-cols-[minmax(0,1fr)] gap-6">
      <Todos todos={todos} />

      <Card className="!p-0">
        <dl className="grid divide-y divide-line sm:grid-cols-2 sm:divide-y-0 xl:grid-cols-4 xl:divide-x">
          <Figure label="People" value={people.total} note={`${people.recent} joined in ${PERIOD_DAYS} days`} />
          <Figure label={`Payments in ${PERIOD_DAYS} days`} value={payments.recent} note={compared(payments.recent, payments.before)} />
          <Figure
            label={`Money moved in ${PERIOD_DAYS} days`}
            value={movedText(payments.moved)}
            note={otherMoney ? `Also ${otherMoney}` : "Test money, no real value yet"}
          />
          <Figure
            label="Approved businesses"
            value={businesses}
            note={`${leads.total} ${leads.total === 1 ? "lead" : "leads"}, ${leads.recent} new in ${PERIOD_DAYS} days`}
          />
        </dl>
      </Card>

      <div className={`grid grid-cols-[minmax(0,1fr)] items-start gap-6 ${data.monitors ? "xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]" : ""}`}>
        <div className="grid grid-cols-[minmax(0,1fr)] gap-6">
          <Card>
            <CardTitle>Payments each day</CardTitle>
            <p className="mt-1 text-sm text-muted">Finished payments and sends, last {PERIOD_DAYS} days, Ghana time.</p>
            <DailyBars days={payments.perDay} unit="payment" />
          </Card>
          {data.recentPayments ? <RecentPayments payments={data.recentPayments} /> : null}
        </div>
        {data.monitors ? <Status data={data} /> : null}
      </div>
    </div>
  );
}

function Todos({ todos }: { todos: Overview["todos"] }) {
  if (!todos.length) {
    return (
      <Card className="flex items-center gap-4">
        <CircleCheck aria-hidden className="size-7 shrink-0 text-success" strokeWidth={1.75} />
        <div>
          <h2 className="font-bold text-ink">Nothing is waiting for you</h2>
          <p className="text-sm text-muted">New ID checks, businesses, feedback and alerts show up here.</p>
        </div>
      </Card>
    );
  }
  return (
    <Card className="!pb-2">
      <CardTitle>Needs you</CardTitle>
      <ul className="mt-3 grid gap-x-10 lg:grid-cols-2">
        {todos.map((t) => (
          <li key={t.key} className="border-t border-line">
            <Link href={t.href} className="group -mx-2 flex items-center gap-4 rounded-xl px-2 py-3.5 hover:bg-slate-50">
              <span aria-hidden className={`size-2.5 shrink-0 rounded-full ${t.urgent ? "bg-red-600" : "bg-amber"}`} />
              <span className="min-w-0 flex-1">
                <span className={`block font-semibold ${t.urgent ? "text-red-700" : "text-ink"}`}>{t.title}</span>
                <span className="block text-sm text-muted">{t.detail}</span>
              </span>
              <ChevronRight aria-hidden className="size-5 shrink-0 text-slate-400 group-hover:text-ink" />
            </Link>
          </li>
        ))}
      </ul>
    </Card>
  );
}

function Figure({ label, value, note }: { label: string; value: number | string; note: string }) {
  return (
    <div className="px-5 py-5 sm:px-6">
      <dt className="text-sm text-muted">{label}</dt>
      <dd className="mt-1 text-3xl font-extrabold tracking-tight text-ink">
        {typeof value === "number" ? value.toLocaleString("en-US") : value}
      </dd>
      <dd className="mt-1 text-sm text-muted">{note}</dd>
    </div>
  );
}

function RecentPayments({ payments }: { payments: NonNullable<Overview["recentPayments"]> }) {
  return (
    <Card className="!pb-2">
      <CardTitle action={<MoreLink href="/admin/wallets">Find a wallet</MoreLink>}>Latest payments</CardTitle>
      {payments.length ? (
        <ul className="mt-2 divide-y divide-line">
          {payments.map((p) => (
            <li key={p.id}>
              <Link href={`/admin/wallets/${p.walletId}`} className="-mx-2 flex items-center gap-4 rounded-xl px-2 py-3 hover:bg-slate-50">
                <span className="min-w-0 flex-1">
                  <span className="block truncate font-semibold text-ink">{p.name || "No name yet"}</span>
                  <span className="block truncate text-sm text-muted">{p.description || p.type}</span>
                </span>
                <span className="shrink-0 text-right">
                  <span className="block font-semibold tabular-nums text-ink">{walletMoney(p.amount, p.currency)}</span>
                  <span className="block text-sm text-muted">{adminDateTime(p.created_at)}</span>
                </span>
              </Link>
            </li>
          ))}
        </ul>
      ) : (
        <Empty icon={ReceiptText} title="No payments yet" />
      )}
    </Card>
  );
}

function Status({ data }: { data: Overview }) {
  const monitors = data.monitors ?? [];
  const stopped = checksStopped(monitors);
  const { ledger, places } = data;
  return (
    <div className="grid grid-cols-[minmax(0,1fr)] gap-6">
      <Card>
        <CardTitle action={<MoreLink href="/admin/alerts">Alerts</MoreLink>}>Is everything working?</CardTitle>
        {stopped ? <p className="mt-2 text-sm font-semibold text-red-700">The checks have stopped, so these may be out of date.</p> : null}
        <ul className="mt-3 divide-y divide-line">
          {monitors.map((m) => (
            <StatusRow key={m.name} label={MONITOR_LABELS[m.name] ?? m.name} ok={m.ok}>
              {m.ok ? "Working" : m.name === "sponsor_balance" ? "Running low" : "Not working"}
            </StatusRow>
          ))}
          <StatusRow label="The books" ok={ledger ? ledger.problem_count === 0 : null}>
            {!ledger ? "Not checked yet" : ledger.problem_count === 0 ? "Agree" : "Don't agree"}
          </StatusRow>
        </ul>
      </Card>
      {places ? <Places places={places} /> : null}
    </div>
  );
}

function StatusRow({ label, ok, children }: { label: string; ok: boolean | null; children: React.ReactNode }) {
  const Icon = ok ? CircleCheck : CircleAlert;
  const colour = ok === null ? "text-muted" : ok ? "text-success" : "text-red-700";
  return (
    <li className="flex items-center justify-between gap-4 py-3">
      <span className="text-ink">{label}</span>
      <span className={`flex items-center gap-1.5 text-sm font-semibold ${colour}`}>
        <Icon aria-hidden className="size-4" />
        {children}
      </span>
    </li>
  );
}

function Places({ places }: { places: NonNullable<Overview["places"]> }) {
  const left = Math.max(0, places.total - places.used);
  const share = places.total ? Math.min(100, (places.used / places.total) * 100) : 100;
  return (
    <Card>
      <CardTitle>New wallets</CardTitle>
      <p className="mt-3 text-3xl font-extrabold tracking-tight text-ink">{left} left</p>
      <div aria-hidden className="mt-3 h-2 overflow-hidden rounded-full bg-slate-200">
        <div className={`h-full rounded-full ${left <= 2 ? "bg-red-600" : "bg-ink"}`} style={{ width: `${share}%` }} />
      </div>
      <p className="mt-2 text-sm text-muted">
        {places.used} of the {places.total} in the plan are used. New people today: {places.people_today} of {places.people_per_day}.
      </p>
    </Card>
  );
}

function MoreLink({ href, children }: { href: string; children: React.ReactNode }) {
  return (
    <Link href={href} className="inline-flex min-h-9 items-center gap-1.5 text-sm font-semibold text-ink underline-offset-4 hover:underline">
      {children}
      <ArrowRight aria-hidden className="size-4" />
    </Link>
  );
}
