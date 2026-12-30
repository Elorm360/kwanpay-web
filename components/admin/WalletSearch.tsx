"use client";

import Link from "next/link";
import { useState } from "react";

import { Avatar, Badge, button, field } from "@/components/admin/ui";
import { adminDate, type WalletSummary } from "@/lib/wallet-admin";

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
    <section className="rounded-2xl border border-line bg-white p-6">
      <form onSubmit={search}>
        <label htmlFor="wallet-search" className="text-sm font-semibold text-ink">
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
            className={`${field} min-w-0 flex-1`}
          />
          <button
            type="submit"
            disabled={busy}
            className={button.primary}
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

      <h2 className="mt-8 text-sm font-semibold text-muted" aria-live="polite">
        {searched
          ? `${wallets.length === 25 ? "First 25 matches" : `${wallets.length} found`} for “${searched}”`
          : "On hold, then newest"}
      </h2>
      {wallets.length === 0 ? (
        <p className="py-10 text-center text-muted">
          {searched ? "No wallet matches. Check the spelling, or try the email." : "No wallets yet."}
        </p>
      ) : (
        <ul className="mt-2 divide-y divide-line">
          {wallets.map((w) => (
            <li key={w.id}>
              <Link
                href={`/admin/wallets/${w.id}`}
                className="-mx-2 flex flex-wrap items-center gap-x-4 gap-y-1 rounded-xl px-2 py-3.5 hover:bg-slate-50"
              >
                <Avatar name={w.full_name} />
                <span className="min-w-0 flex-1 basis-40">
                  <span className="block font-semibold text-ink">{w.full_name || "No name yet"}</span>
                  <span className="block break-all text-sm text-muted">{w.email ?? "No email"}</span>
                </span>
                {w.on_hold ? (
                  <Badge tone="bad">On hold</Badge>
                ) : null}
                <span className="text-sm text-muted sm:text-right">
                  <span className="block font-mono text-slate-700">{w.wallet_id}</span>
                  Joined {adminDate(w.created_at)}
                </span>
              </Link>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
