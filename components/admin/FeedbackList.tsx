"use client";

import { MessageSquareText } from "lucide-react";
import { useState } from "react";
import { useRouter } from "next/navigation";

import { Badge, button, Card, Empty, ErrorNote, field, Tabs, type Tone } from "@/components/admin/ui";
import {
  FEEDBACK_KIND_LABELS,
  type AdminFeedback,
  type FeedbackStatus,
} from "@/lib/feedback-admin";

const TABS: { key: FeedbackStatus; label: string }[] = [
  { key: "new", label: "New" },
  { key: "done", label: "Done" },
];

const KIND_TONES: Record<AdminFeedback["kind"], Tone> = { problem: "bad", idea: "wait", other: "neutral" };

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
      <div className="mb-5">
        <Tabs label="Feedback" value={tab} onChange={setTab} tabs={TABS.map((t) => ({ ...t, count: count(t.key) }))} />
      </div>

      <ErrorNote className="mb-4">{error}</ErrorNote>

      {visible.length === 0 ? (
        <Card className="!p-0">
          <Empty icon={MessageSquareText} title={tab === "new" ? "No new feedback" : "Nothing marked done yet"}>
            {tab === "new" ? "Testers send it from Profile, then Send feedback, in the app." : null}
          </Empty>
        </Card>
      ) : (
        <ul className="grid gap-4">
          {visible.map((item) => (
            <li key={item.id} className="rounded-2xl border border-line bg-white p-6">
              <div className="flex flex-wrap items-center gap-3 text-sm">
                <Badge tone={KIND_TONES[item.kind]}>{FEEDBACK_KIND_LABELS[item.kind]}</Badge>
                <span className="font-semibold text-ink">
                  {item.full_name ?? "Unnamed tester"}
                </span>
                {item.email ? (
                  <a href={`mailto:${item.email}`} className="text-muted underline">
                    {item.email}
                  </a>
                ) : null}
                <span className="ml-auto text-muted">{formatDateTime(item.created_at)}</span>
              </div>

              <p className="mt-4 whitespace-pre-wrap leading-7 text-slate-800">{item.message}</p>

              <p className="mt-3 text-sm text-muted">
                {[
                  item.screen && `From: ${item.screen}`,
                  item.app_version && `App ${item.app_version}`,
                  item.device,
                ]
                  .filter(Boolean)
                  .join(" · ")}
              </p>

              <div className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-end">
                <label className="flex-1 text-sm text-muted">
                  Team note (only admins see it)
                  <input
                    type="text"
                    maxLength={1000}
                    defaultValue={item.admin_note ?? ""}
                    onChange={(e) => setNotes((n) => ({ ...n, [item.id]: e.target.value }))}
                    className={`${field} mt-1 w-full`}
                  />
                </label>
                <button
                  type="button"
                  disabled={busyId === item.id}
                  onClick={() => setStatus(item, item.status === "new" ? "done" : "new")}
                  className={button.primary}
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
