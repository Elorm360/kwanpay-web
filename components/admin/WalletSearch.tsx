"use client";

import Link from "next/link";
import { useState } from "react";

import { adminDateTime, type WalletSummary } from "@/lib/wallet-admin";

export default function WalletSearch({ initialWallets }: { initialWallets: WalletSummary[] }) {
  const [query, setQuery] = useState("");
  const [searched, setSearched] = useState("");
  const [wallets, setWallets] = useState(initialWallets);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function search(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const response = await fetch("/api/admin/wallets/search", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ query }),
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.error ?? "Unable to search right now.");
      setWallets(body.wallets);
      setSearched(query.trim());
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unable to search right now.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="rounded-3xl border border-slate-200 bg-white p-6">
      <form onSubmit={search}>
        <label htmlFor="wallet-search" className="text-sm font-semibold text-[#1E2340]">
          Find a wallet
        </label>
        <div className="mt-2 flex flex-col gap-3 sm:flex-row">
          <input
            id="wallet-search"
            type="search"
            maxLength={200}
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Name, email, wallet ID or payment reference"
            className="min-w-0 flex-1 rounded-xl border border-slate-300 px-4 py-2.5 text-slate-800"
          />
          <button
            type="submit"
            disabled={busy}
            className="rounded-xl bg-[#1E2340] px-6 py-2.5 text-sm font-semibold text-white disabled:opacity-60"
          >
            {busy ? "Searching…" : "Search"}
          </button>
        </div>
      </form>

      {error ? (
        <p role="alert" className="mt-4 rounded-2xl bg-red-50 px-4 py-3 text-sm text-red-700">
          {error}
        </p>
      ) : null}

      <h2 className="mt-8 text-sm font-semibold text-slate-500" aria-live="polite">
        {searched
          ? `${wallets.length === 25 ? "First 25 matches" : `${wallets.length} found`} for “${searched}”`
          : "On hold, then newest"}
      </h2>
      {wallets.length === 0 ? (
        <p className="py-10 text-center text-slate-500">
          {searched ? "No wallet matches. Check the spelling, or try the email." : "No wallets yet."}
        </p>
      ) : (
        <ul className="mt-2 divide-y divide-slate-200">
          {wallets.map((w) => (
            <li key={w.id}>
              <Link
                href={`/admin/wallets/${w.id}`}
                className="flex flex-wrap items-center gap-x-4 gap-y-1 rounded-xl px-2 py-4 hover:bg-slate-50"
              >
                <span className="min-w-0 flex-1 basis-56">
                  <span className="block font-semibold text-[#1E2340]">{w.full_name || "No name yet"}</span>
                  <span className="block break-all text-sm text-slate-500">{w.email ?? "No email"}</span>
                </span>
                {w.on_hold ? (
                  <span className="rounded-full bg-red-50 px-3 py-1 text-sm font-semibold text-red-700">On hold</span>
                ) : null}
                <span className="text-right text-sm text-slate-500">
                  <span className="block font-mono text-slate-700">{w.wallet_id}</span>
                  Joined {adminDateTime(w.created_at).split(",")[0]}
                </span>
              </Link>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
