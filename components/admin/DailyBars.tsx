"use client";

import { useState } from "react";

import type { DayCount } from "@/lib/admin-overview";

const dayLabel = (day: string) =>
  new Date(`${day}T00:00:00Z`).toLocaleDateString("en-GB", { day: "numeric", month: "short", timeZone: "UTC" });

/** A round top for the axis, so its middle line is a whole number too. */
function axisTop(max: number): number {
  if (max <= 2) return 2;
  const step = 10 ** Math.floor(Math.log10(max));
  const top = [1, 2, 4, 6, 8, 10].map((m) => m * step).find((t) => t >= max && t % 2 === 0);
  return top ?? 10 * step;
}

/** One bar a day. The same numbers follow as a table for screen readers. */
export default function DailyBars({ days, unit }: { days: DayCount[]; unit: string }) {
  const [active, setActive] = useState<number | null>(null);
  const top = axisTop(Math.max(...days.map((d) => d.count)));
  const shown = active === null ? null : days[active];

  return (
    <figure className="mt-5">
      <div aria-hidden className="flex gap-3">
        <div className="flex h-44 w-6 flex-col justify-between text-right text-xs tabular-nums text-muted">
          {[top, top / 2, 0].map((n) => (
            <span key={n} className="-my-2">{n}</span>
          ))}
        </div>
        <div className="relative h-44 min-w-0 flex-1" onPointerLeave={() => setActive(null)}>
          {["top-0", "top-1/2", "bottom-0"].map((at) => (
            <div key={at} className={`absolute inset-x-0 h-px bg-line ${at}`} />
          ))}
          <div className="absolute inset-0 flex">
            {days.map((d, i) => (
              <div
                key={d.day}
                onPointerEnter={() => setActive(i)}
                className={`flex h-full flex-1 items-end justify-center px-px ${active === i ? "bg-slate-100/70" : ""}`}
              >
                {d.count ? (
                  <div
                    className={`w-full max-w-6 rounded-t ${active === null || active === i ? "bg-ink" : "bg-ink/50"}`}
                    style={{ height: `${(d.count / top) * 100}%` }}
                  />
                ) : null}
              </div>
            ))}
          </div>
          {shown && active !== null ? (
            <div
              className={`pointer-events-none absolute -top-2 z-10 whitespace-nowrap rounded-lg bg-ink px-3 py-2 text-xs text-white ${
                active < days.length / 2 ? "" : "-translate-x-full"
              }`}
              style={{ left: `${((active + 0.5) / days.length) * 100}%` }}
            >
              <span className="block text-sm font-bold tabular-nums">
                {shown.count} {shown.count === 1 ? unit : `${unit}s`}
              </span>
              {dayLabel(shown.day)}
            </div>
          ) : null}
        </div>
      </div>
      <div aria-hidden className="ml-9 mt-3 flex justify-between text-xs text-muted">
        <span>{dayLabel(days[0].day)}</span>
        <span>{dayLabel(days[Math.floor((days.length - 1) / 2)].day)}</span>
        <span>Today</span>
      </div>
      <table className="sr-only">
        <caption>{unit}s each day</caption>
        <tbody>
          {days.map((d) => (
            <tr key={d.day}>
              <th scope="row">{dayLabel(d.day)}</th>
              <td>{d.count}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  );
}
