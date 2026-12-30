"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";

import { button, field } from "@/components/admin/ui";
import type { AlertRecipient } from "@/lib/system-alerts";

export default function AlertRecipients({
  recipients,
  canEdit,
}: {
  recipients: AlertRecipient[];
  canEdit: boolean;
}) {
  const router = useRouter();
  const [refreshing, startRefresh] = useTransition();
  const [email, setEmail] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(null);
  const working = busy || refreshing;

  async function send(path: string, body: object, done: string) {
    setBusy(true);
    setMessage(null);
    try {
      const response = await fetch(`/api/admin/alerts/${path}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.error ?? "That didn't work. Try again.");
      setMessage({ ok: true, text: done });
      startRefresh(() => router.refresh());
      return true;
    } catch (e) {
      setMessage({ ok: false, text: e instanceof Error ? e.message : "That didn't work. Try again." });
      return false;
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="rounded-2xl border border-line bg-white p-6">
      <h2 className="font-bold text-ink">Who gets alerts</h2>
      <p className="mt-2 text-sm leading-6 text-muted">
        Alerts go to phones signed in to these KwanPay app accounts.
      </p>
      {recipients.length ? (
        <ul className="mt-3 divide-y divide-line">
          {recipients.map((r) => (
            <li key={r.email} className="flex items-center justify-between gap-3 py-3">
              <span className="min-w-0">
                <span className="block break-all font-semibold text-ink">{r.email}</span>
                <span className={`block text-sm ${r.phones ? "text-muted" : "font-semibold text-red-700"}`}>
                  {r.phones === 0
                    ? "No phone signed in, so nothing arrives"
                    : `${r.phones} ${r.phones === 1 ? "phone" : "phones"}`}
                </span>
              </span>
              {canEdit ? (
                <button
                  type="button"
                  disabled={working}
                  onClick={() => send("recipients", { email: r.email, on: false }, "Removed.")}
                  aria-label={`Remove ${r.email}`}
                  className={`${button.quiet} shrink-0`}
                >
                  Remove
                </button>
              ) : null}
            </li>
          ))}
        </ul>
      ) : (
        <p className="mt-3 font-semibold text-red-700">Nobody yet, so alerts only show here.</p>
      )}

      {canEdit ? (
        <>
          <form
            className="mt-4"
            onSubmit={async (event) => {
              event.preventDefault();
              if (await send("recipients", { email, on: true }, "Added.")) setEmail("");
            }}
          >
            <label htmlFor="alert-email" className="text-sm font-semibold text-ink">
              Add an app account
            </label>
            <input
              id="alert-email"
              type="email"
              required
              maxLength={254}
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="The email they use in the app"
              className={`${field} mt-2 w-full`}
            />
            <button
              type="submit"
              disabled={working}
              className={`${button.primary} mt-3`}
            >
              {working ? "Working…" : "Add"}
            </button>
          </form>
          {recipients.length ? (
            <button
              type="button"
              disabled={working}
              onClick={() => send("test", {}, "Test sent. It should arrive within a minute.")}
              className={`${button.secondary} mt-6`}
            >
              Send a test alert
            </button>
          ) : null}
        </>
      ) : null}
      {message ? (
        <p
          role={message.ok ? "status" : "alert"}
          className={`mt-4 text-sm font-semibold ${message.ok ? "text-success" : "text-red-700"}`}
        >
          {message.text}
        </p>
      ) : null}
    </section>
  );
}
