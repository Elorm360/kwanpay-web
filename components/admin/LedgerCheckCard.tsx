"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";

import { adminDateTime, type LedgerCheck } from "@/lib/wallet-admin";

export default function LedgerCheckCard({ check }: { check: LedgerCheck | null }) {
  const router = useRouter();
  const [refreshing, startRefresh] = useTransition();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const working = busy || refreshing;
  const healthy = check?.problem_count === 0;

  async function run() {
    setBusy(true);
    setError(null);
    try {
      const response = await fetch("/api/admin/ledger-check", { method: "POST" });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.error ?? "The check could not run. Try again.");
      startRefresh(() => router.refresh());
    } catch (e) {
      setError(e instanceof Error ? e.message : "The check could not run. Try again.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="rounded-3xl border border-slate-200 bg-white p-6">
      <h2 className="font-bold text-[#1E2340]">Do the books agree?</h2>
      <p className="mt-2 text-sm leading-6 text-slate-600">
        Every night at 2:30 (Ghana time), each balance is compared with the record of every payment behind it.
      </p>
      <p className={`mt-4 text-lg font-bold ${healthy ? "text-[#18794E]" : check ? "text-red-700" : "text-slate-500"}`}>
        {!check
          ? "Not checked yet"
          : healthy
            ? "Yes, everything agrees"
            : `No, ${check.problem_count} ${check.problem_count === 1 ? "problem" : "problems"} found`}
      </p>
      {check ? (
        <p className="mt-1 text-sm text-slate-500">
          Last checked {adminDateTime(check.checked_at)}, {check.checked_by ? "by an admin" : "automatically"}
        </p>
      ) : null}

      {check && check.problems.length > 0 ? (
        <ul className="mt-4 space-y-3 text-sm">
          {check.problems.map((p, i) => (
            <li key={i} className="rounded-xl bg-red-50 p-3 text-red-900">
              <span className="block font-semibold first-letter:uppercase">{p.problem}</span>
              <span className="block break-all font-mono text-xs">{p.subject}</span>
              <span className="block">
                {p.cached === null ? "" : `Balance shown: ${p.cached} · `}Record says: {p.ledger}
              </span>
            </li>
          ))}
        </ul>
      ) : null}

      {error ? (
        <p role="alert" className="mt-4 rounded-xl bg-red-50 px-4 py-3 text-sm text-red-700">
          {error}
        </p>
      ) : null}
      <button
        type="button"
        onClick={run}
        disabled={working}
        className="mt-5 rounded-xl border border-slate-300 px-5 py-2.5 text-sm font-semibold text-[#1E2340] hover:border-[#1E2340] disabled:opacity-60"
      >
        {working ? "Checking…" : "Check now"}
      </button>
    </section>
  );
}
