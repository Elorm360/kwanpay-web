import type { LucideIcon } from "lucide-react";

/** The admin area's shared look. Colours are the design tokens in globals.css. */

const buttonBase =
  "inline-flex min-h-11 items-center justify-center gap-2 rounded-xl px-5 py-2.5 text-sm font-semibold transition-colors disabled:cursor-not-allowed disabled:opacity-50";

export const button = {
  primary: `${buttonBase} bg-ink text-white hover:bg-ink-soft`,
  secondary: `${buttonBase} border border-slate-300 bg-white text-ink hover:border-ink`,
  quiet: `${buttonBase} text-muted hover:bg-slate-100 hover:text-ink`,
  danger: `${buttonBase} bg-red-700 text-white hover:bg-red-800`,
};

export const field =
  "min-h-11 rounded-xl border border-slate-300 bg-white px-3.5 py-2.5 text-sm text-ink placeholder:text-slate-500 focus:border-ink focus:outline-none focus:ring-2 focus:ring-amber/50 disabled:bg-slate-50 disabled:text-muted";

export function Card({ className = "", ...props }: React.ComponentProps<"section">) {
  return <section className={`rounded-2xl border border-line bg-white p-5 sm:p-6 ${className}`} {...props} />;
}

export function CardTitle({ children, action }: { children: React.ReactNode; action?: React.ReactNode }) {
  return (
    <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1">
      <h2 className="text-base font-bold text-ink">{children}</h2>
      {action}
    </div>
  );
}

export function PageHeader({
  title,
  children,
  action,
}: {
  title: React.ReactNode;
  children?: React.ReactNode;
  action?: React.ReactNode;
}) {
  return (
    <header className="mb-6 flex flex-wrap items-end justify-between gap-4 sm:mb-8">
      <div className="min-w-0">
        <h1 className="text-2xl font-extrabold tracking-tight text-ink sm:text-3xl">{title}</h1>
        {children ? <p className="mt-1.5 text-muted">{children}</p> : null}
      </div>
      {action}
    </header>
  );
}

const TONES = {
  neutral: "bg-slate-100 text-slate-700",
  info: "bg-blue-50 text-blue-800",
  wait: "bg-amber-tint text-amber-ink",
  good: "bg-emerald-50 text-success",
  bad: "bg-red-50 text-red-700",
};
export type Tone = keyof typeof TONES;

export function Badge({ tone = "neutral", children }: { tone?: Tone; children: React.ReactNode }) {
  return (
    <span className={`inline-flex items-center whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-semibold ${TONES[tone]}`}>
      {children}
    </span>
  );
}

export function Avatar({ name }: { name: string | null }) {
  return (
    <span aria-hidden className="flex size-10 shrink-0 items-center justify-center rounded-full bg-ink text-sm font-bold text-white">
      {(name?.trim() || "?").slice(0, 1).toUpperCase()}
    </span>
  );
}

export function Empty({ icon: Icon, title, children }: { icon: LucideIcon; title: string; children?: React.ReactNode }) {
  return (
    <div className="px-6 py-14 text-center">
      <Icon aria-hidden className="mx-auto size-8 text-slate-400" strokeWidth={1.5} />
      <p className="mt-3 font-semibold text-ink">{title}</p>
      {children ? <p className="mx-auto mt-1 max-w-sm text-sm text-muted">{children}</p> : null}
    </div>
  );
}

export function ErrorNote({ children, className = "" }: { children: React.ReactNode; className?: string }) {
  return children ? (
    <p role="alert" className={`rounded-xl bg-red-50 px-4 py-3 text-sm font-medium text-red-700 ${className}`}>
      {children}
    </p>
  ) : null;
}

export function Fact({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="min-w-0">
      <dt className="text-sm text-muted">{label}</dt>
      <dd className="mt-0.5 font-semibold text-ink [overflow-wrap:anywhere]">{children}</dd>
    </div>
  );
}

/** One choice out of a few, each with how many it holds. */
export function Tabs<K extends string>({
  tabs,
  value,
  onChange,
  label,
}: {
  tabs: { key: K; label: string; count: number }[];
  value: K;
  onChange: (key: K) => void;
  label: string;
}) {
  return (
    <div role="group" aria-label={label} className="flex flex-wrap gap-1.5">
      {tabs.map((t) => (
        <button
          key={t.key}
          type="button"
          aria-pressed={value === t.key}
          onClick={() => onChange(t.key)}
          className={`inline-flex min-h-10 items-center gap-2 rounded-full px-4 text-sm font-semibold transition-colors ${
            value === t.key ? "bg-ink text-white" : "bg-slate-100 text-slate-700 hover:bg-slate-200"
          }`}
        >
          {t.label}
          <span className={`tabular-nums ${value === t.key ? "text-white/75" : "text-muted"}`}>{t.count}</span>
        </button>
      ))}
    </div>
  );
}
