"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";

import {
  FEEDBACK_KIND_LABELS,
  type AdminFeedback,
  type FeedbackStatus,
} from "@/lib/feedback-admin";

const TABS: { key: FeedbackStatus; label: string }[] = [
  { key: "new", label: "New" },
  { key: "done", label: "Done" },
];

const KIND_STYLES: Record<AdminFeedback["kind"], string> = {
  problem: "bg-red-50 text-red-700",
  idea: "bg-amber-50 text-[#8F5718]",
  other: "bg-slate-100 text-slate-600",
};

function formatDateTime(value: string) {
  return new Intl.DateTimeFormat("en-GB", {
    day: "numeric",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
  }).format(new Date(value));
}

export default function FeedbackList({ initialFeedback }: { initialFeedback: AdminFeedback[] }) {
  const router = useRouter();
  const [items, setItems] = useState(initialFeedback);
  const [tab, setTab] = useState<FeedbackStatus>("new");
  const [notes, setNotes] = useState<Record<string, string>>({});
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const visible = items.filter((f) => f.status === tab);
  const count = (status: FeedbackStatus) => items.filter((f) => f.status === status).length;

  async function setStatus(item: AdminFeedback, status: FeedbackStatus) {
    setBusyId(item.id);
    setError(null);
    const note = notes[item.id];
    try {
      const response = await fetch(`/api/admin/feedback/${item.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(note === undefined ? { status } : { status, note }),
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.error ?? "Unable to save.");
      setItems((all) => all.map((f) => (f.id === item.id ? { ...f, ...body.feedback } : f)));
      router.refresh();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unable to save.");
    } finally {
      setBusyId(null);
    }
  }

  return (
    <section>
      <div className="mb-6 flex gap-2">
        {TABS.map((t) => (
          <button
            key={t.key}
            type="button"
            onClick={() => setTab(t.key)}
            className={`rounded-full px-4 py-2 text-sm font-semibold ${
              tab === t.key
                ? "bg-[#1E2340] text-white"
                : "bg-white text-slate-600 hover:text-[#1E2340]"
            }`}
          >
            {t.label} ({count(t.key)})
          </button>
        ))}
      </div>

      {error ? (
        <p role="alert" className="mb-4 rounded-2xl bg-red-50 px-4 py-3 text-sm text-red-700">
          {error}
        </p>
      ) : null}

      {visible.length === 0 ? (
        <div className="rounded-3xl border border-slate-200 bg-white p-10 text-center text-slate-500">
          {tab === "new"
            ? "No new feedback. Testers send it from Profile → Send feedback in the app."
            : "Nothing marked done yet."}
        </div>
      ) : (
        <ul className="grid gap-4">
          {visible.map((item) => (
            <li key={item.id} className="rounded-3xl border border-slate-200 bg-white p-6">
              <div className="flex flex-wrap items-center gap-3 text-sm">
                <span className={`rounded-full px-3 py-1 font-semibold ${KIND_STYLES[item.kind]}`}>
                  {FEEDBACK_KIND_LABELS[item.kind]}
                </span>
                <span className="font-semibold text-[#1E2340]">
                  {item.full_name ?? "Unnamed tester"}
                </span>
                {item.email ? (
                  <a href={`mailto:${item.email}`} className="text-slate-500 underline">
                    {item.email}
                  </a>
                ) : null}
                <span className="ml-auto text-slate-400">{formatDateTime(item.created_at)}</span>
              </div>

              <p className="mt-4 whitespace-pre-wrap leading-7 text-slate-800">{item.message}</p>

              <p className="mt-3 text-xs text-slate-400">
                {[
                  item.screen && `From: ${item.screen}`,
                  item.app_version && `App ${item.app_version}`,
                  item.device,
                ]
                  .filter(Boolean)
                  .join(" · ")}
              </p>

              <div className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-end">
                <label className="flex-1 text-sm text-slate-600">
                  Team note (only admins see it)
                  <input
                    type="text"
                    maxLength={1000}
                    defaultValue={item.admin_note ?? ""}
                    onChange={(e) => setNotes((n) => ({ ...n, [item.id]: e.target.value }))}
                    className="mt-1 w-full rounded-xl border border-slate-300 px-3 py-2 text-slate-800"
                  />
                </label>
                <button
                  type="button"
                  disabled={busyId === item.id}
                  onClick={() => setStatus(item, item.status === "new" ? "done" : "new")}
                  className="rounded-xl bg-[#D98E3B] px-5 py-2.5 text-sm font-semibold text-[#1E2340] disabled:opacity-60"
                >
                  {busyId === item.id
                    ? "Saving…"
                    : item.status === "new"
                      ? "Mark done"
                      : "Move back to new"}
                </button>
              </div>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
