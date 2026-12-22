"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";

import { adminDateTime, type WalletDetail } from "@/lib/wallet-admin";

/** The wallet's hold: what it is now, and the form to change it. */
export default function WalletHold({ wallet, canRelease }: { wallet: WalletDetail; canRelease: boolean }) {
  const router = useRouter();
  const [refreshing, startRefresh] = useTransition();
  const [open, setOpen] = useState(false);
  const [reason, setReason] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const held = wallet.hold !== null;
  const working = busy || refreshing;

  async function save(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const response = await fetch(`/api/admin/wallets/${wallet.id}/hold`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ hold: !held, reason }),
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.error ?? "Unable to save. Try again.");
      setOpen(false);
      setReason("");
      startRefresh(() => router.refresh());
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unable to save. Try again.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <section
      className={`rounded-3xl border p-6 ${held ? "border-red-200 bg-red-50" : "border-slate-200 bg-white"}`}
    >
      <h2 className={`font-bold ${held ? "text-red-800" : "text-[#1E2340]"}`}>
        {held ? "This wallet is on hold" : "Not on hold"}
      </h2>
      {wallet.hold ? (
        <p className="mt-2 text-sm leading-6 text-red-900">
          Since {adminDateTime(wallet.hold.placed_at)}. Reason: {wallet.hold.reason}
        </p>
      ) : null}
      <p className={`mt-2 text-sm leading-6 ${held ? "text-red-900" : "text-slate-600"}`}>
        {held
          ? "No money can be sent, paid, converted or withdrawn. Money can still arrive."
          : "A hold stops money going out: sending, paying, converting and withdrawing. Money can still arrive."}
      </p>

      {held && !canRelease ? (
        <p className="mt-4 text-sm font-semibold text-red-900">Only an admin or owner can release it.</p>
      ) : !open ? (
        <button
          type="button"
          onClick={() => setOpen(true)}
          disabled={working}
          className="mt-4 rounded-xl border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-[#1E2340] hover:border-[#1E2340] disabled:opacity-60"
        >
          {working ? "Saving…" : held ? "Release the hold" : "Put on hold"}
        </button>
      ) : (
        <form onSubmit={save} className="mt-4">
          <label htmlFor="hold-reason" className="text-sm font-semibold text-[#1E2340]">
            {held ? "Why is it safe to release?" : "Why put it on hold?"}
          </label>
          <textarea
            id="hold-reason"
            required
            minLength={5}
            maxLength={500}
            rows={3}
            autoFocus
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            className="mt-2 w-full rounded-xl border border-slate-300 bg-white px-4 py-2.5 text-slate-800"
          />
          <p className="mt-1 text-sm text-slate-600">
            Kept permanently with your name. The customer doesn&apos;t see it.
          </p>
          {error ? (
            <p role="alert" className="mt-3 text-sm font-semibold text-red-700">
              {error}
            </p>
          ) : null}
          <div className="mt-4 flex flex-wrap gap-3">
            <button
              type="submit"
              disabled={working}
              className={`rounded-xl px-5 py-2.5 text-sm font-semibold text-white disabled:opacity-60 ${
                held ? "bg-[#1E2340]" : "bg-red-700"
              }`}
            >
              {working ? "Saving…" : held ? "Release the hold" : "Put on hold"}
            </button>
            <button
              type="button"
              onClick={() => {
                setOpen(false);
                setError(null);
              }}
              disabled={working}
              className="rounded-xl px-4 py-2.5 text-sm font-semibold text-slate-600"
            >
              Cancel
            </button>
          </div>
        </form>
      )}
    </section>
  );
}
