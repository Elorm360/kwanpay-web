import { checksStopped, MONITOR_LABELS, type SystemAlert, type SystemMonitor } from "@/lib/system-alerts";
import { adminDateTime } from "@/lib/wallet-admin";

const card = "rounded-3xl border border-slate-200 bg-white p-6";

/** What is wrong now, what is being watched, and what went wrong before. */
export default function AlertsView({
  open,
  past,
  monitors,
}: {
  open: SystemAlert[];
  past: SystemAlert[];
  monitors: SystemMonitor[];
}) {
  const stopped = checksStopped(monitors);
  return (
    <div className="grid gap-6">
      {open.length ? (
        <section className="rounded-3xl border border-red-200 bg-red-50 p-6">
          <h2 className="font-bold text-red-800">Needs you now</h2>
          <ul className="mt-4 space-y-5">
            {open.map((a) => (
              <li key={a.id}>
                <p className="text-lg font-bold text-red-900">{a.title}</p>
                <p className="mt-1 text-red-900 [overflow-wrap:anywhere]">{a.body}</p>
                <p className="mt-1 text-sm text-red-800">Since {adminDateTime(a.opened_at)}</p>
              </li>
            ))}
          </ul>
        </section>
      ) : (
        <section className={card}>
          <h2 className={`text-lg font-bold ${stopped ? "text-red-700" : "text-[#18794E]"}`}>
            {stopped ? "Nothing is being checked right now" : "Nothing is wrong"}
          </h2>
          <p className="mt-1 text-sm text-slate-600">
            {stopped
              ? "The outside checks haven't reported lately, so problems could be missed."
              : "KwanPay checks itself every ten minutes."}
          </p>
        </section>
      )}

      <section className={card}>
        <h2 className="font-bold text-[#1E2340]">Outside services</h2>
        {monitors.length ? (
          <ul className="mt-2 divide-y divide-slate-200">
            {monitors.map((m) => (
              <li key={m.name} className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 py-3">
                <span className="font-semibold text-[#1E2340]">{MONITOR_LABELS[m.name] ?? m.name}</span>
                <span className="w-full sm:w-auto sm:text-right">
                  <span className={`font-semibold ${m.ok ? "text-[#18794E]" : "text-red-700"}`}>
                    {m.ok ? "Working" : m.name === "sponsor_balance" ? "Running low" : "Not working"}
                  </span>
                  <span className="block text-sm text-slate-500">
                    {m.detail ? `${m.detail} ` : ""}Checked {adminDateTime(m.checked_at)}
                  </span>
                </span>
              </li>
            ))}
          </ul>
        ) : (
          <p className="mt-2 text-slate-500">Not checked yet.</p>
        )}
        <p className="mt-3 text-sm leading-6 text-slate-500">
          Also watched: unfinished payments, money waiting over a day, phone notifications, the books, wrong admin
          passwords and jumps in sign-ups.
        </p>
      </section>

      <section className={card}>
        <h2 className="font-bold text-[#1E2340]">Past problems</h2>
        {past.length ? (
          <ul className="mt-2 divide-y divide-slate-200">
            {past.map((a) => (
              <li key={a.id} className="py-3">
                <p className="font-semibold text-[#1E2340]">{a.title}</p>
                <p className="text-sm text-slate-600 [overflow-wrap:anywhere]">{a.body}</p>
                <p className="text-sm text-slate-500">
                  {adminDateTime(a.opened_at)} to {adminDateTime(a.resolved_at ?? a.opened_at)}
                </p>
              </li>
            ))}
          </ul>
        ) : (
          <p className="mt-2 text-slate-500">None so far.</p>
        )}
      </section>
    </div>
  );
}
