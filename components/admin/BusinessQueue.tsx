"use client";

import { useMemo, useState } from "react";
import { useRouter } from "next/navigation";

import {
  BUSINESS_CATEGORY_LABELS,
  type AdminBusiness,
  type BusinessStatus,
} from "@/lib/business-admin";

const TABS: { key: BusinessStatus; label: string }[] = [
  { key: "pending", label: "Waiting" },
  { key: "approved", label: "Approved" },
  { key: "suspended", label: "Suspended" },
  { key: "rejected", label: "Rejected" },
];

type Decision = "approve" | "reject" | "suspend";

function formatDate(value: string | null) {
  if (!value) return "";
  return new Intl.DateTimeFormat("en-GB", {
    day: "numeric",
    month: "short",
    year: "numeric",
  }).format(new Date(value));
}

function shortKey(key: string) {
  return `${key.slice(0, 6)}…${key.slice(-6)}`;
}

export default function BusinessQueue({
  initialBusinesses,
}: {
  initialBusinesses: AdminBusiness[];
}) {
  const router = useRouter();
  const [businesses, setBusinesses] = useState(initialBusinesses);
  const [tab, setTab] = useState<BusinessStatus>("pending");
  const [selectedId, setSelectedId] = useState<string | null>(
    initialBusinesses.find((b) => b.status === "pending")?.id ?? null
  );

  const counts = useMemo(() => {
    const result: Record<BusinessStatus, number> = {
      pending: 0,
      approved: 0,
      suspended: 0,
      rejected: 0,
    };
    for (const b of businesses) result[b.status] += 1;
    return result;
  }, [businesses]);

  const visible = businesses.filter((b) => b.status === tab);
  const selected = businesses.find((b) => b.id === selectedId) ?? null;

  function updated(next: Partial<AdminBusiness> & { id: string }) {
    setBusinesses((list) => list.map((b) => (b.id === next.id ? { ...b, ...next } : b)));
    router.refresh();
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[420px_1fr]">
      <section className="rounded-3xl border border-slate-200 bg-white p-4 sm:p-6">
        <div className="flex flex-wrap gap-2">
          {TABS.map((t) => (
            <button
              key={t.key}
              onClick={() => setTab(t.key)}
              className={`rounded-full px-4 py-2 text-sm font-semibold ${
                tab === t.key
                  ? "bg-[#1E2340] text-white"
                  : "bg-slate-100 text-slate-600 hover:bg-slate-200"
              }`}
            >
              {t.label} ({counts[t.key]})
            </button>
          ))}
        </div>

        {visible.length === 0 ? (
          <p className="mt-8 text-sm text-slate-500">
            {tab === "pending" ? "No businesses are waiting for review." : "None yet."}
          </p>
        ) : (
          <ul className="mt-6 space-y-2">
            {visible.map((b) => (
              <li key={b.id}>
                <button
                  onClick={() => setSelectedId(b.id)}
                  className={`w-full rounded-2xl border p-4 text-left ${
                    b.id === selectedId
                      ? "border-[#1E2340] bg-slate-50"
                      : "border-slate-200 hover:bg-slate-50"
                  }`}
                >
                  <p className="font-semibold text-[#1E2340]">{b.display_name}</p>
                  <p className="mt-1 text-sm text-slate-500">
                    {BUSINESS_CATEGORY_LABELS[b.category] ?? b.category} ·{" "}
                    {[b.city, b.country].filter(Boolean).join(", ")} · applied{" "}
                    {formatDate(b.created_at)}
                  </p>
                </button>
              </li>
            ))}
          </ul>
        )}
      </section>

      {selected ? (
        <BusinessDetail key={selected.id} business={selected} onUpdated={updated} />
      ) : (
        <section className="rounded-3xl border border-slate-200 bg-white p-8 text-slate-500">
          Choose a business to review.
        </section>
      )}
    </div>
  );
}

function BusinessDetail({
  business,
  onUpdated,
}: {
  business: AdminBusiness;
  onUpdated: (next: Partial<AdminBusiness> & { id: string }) => void;
}) {
  const [decision, setDecision] = useState<Decision | null>(null);
  const [note, setNote] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const actions: Decision[] =
    business.status === "pending"
      ? ["approve", "reject"]
      : business.status === "approved"
        ? ["suspend"]
        : business.status === "suspended"
          ? ["approve"]
          : [];

  async function submit(choice: Decision) {
    setSaving(true);
    setError(null);
    const response = await fetch(`/api/admin/businesses/${business.id}/review`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ decision: choice, note: note.trim() || undefined }),
    });
    const body = await response.json().catch(() => ({}));
    setSaving(false);
    if (!response.ok) {
      setError(body.error ?? "Unable to save the decision.");
      return;
    }
    setDecision(null);
    setNote("");
    onUpdated({ id: business.id, ...body.business });
  }

  const rows: [string, string | null][] = [
    ["Legal name", business.legal_name],
    ["Category", BUSINESS_CATEGORY_LABELS[business.category] ?? business.category],
    ["Location", [business.city, business.country].filter(Boolean).join(", ")],
    ["Email", business.contact_email],
    ["Phone", business.contact_phone],
    ["Website", business.website],
    [
      "Receiving account",
      business.stellar_receiving_key
        ? `${shortKey(business.stellar_receiving_key)} (${
            business.receiving_key_source === "kwanpay" ? "DFNS wallet from KwanPay" : "their own"
          })`
        : business.status === "approved"
          ? "Created when the owner next opens the business portal"
          : "Created by KwanPay after approval",
    ],
    ["Paid requests", String(business.paid_requests)],
    ["Review note", business.review_note],
    ["Reviewed", formatDate(business.reviewed_at) || null],
  ];

  return (
    <section className="rounded-3xl border border-slate-200 bg-white p-6 sm:p-8">
      <p className="text-sm font-semibold uppercase tracking-[0.2em] text-[#D98E3B]">
        {business.status}
      </p>
      <h2 className="mt-2 text-3xl font-black text-[#1E2340]">{business.display_name}</h2>

      <dl className="mt-6 grid gap-x-8 gap-y-4 sm:grid-cols-2">
        {rows
          .filter(([, value]) => value)
          .map(([label, value]) => (
            <div key={label}>
              <dt className="text-xs font-semibold uppercase tracking-wide text-slate-500">
                {label}
              </dt>
              <dd className="mt-1 break-words text-slate-800">{value}</dd>
            </div>
          ))}
      </dl>

      {actions.length > 0 ? (
        <div className="mt-8 border-t border-slate-200 pt-6">
          {decision && decision !== "approve" ? (
            <div className="space-y-3">
              <label className="block text-sm font-semibold text-slate-700" htmlFor="business-note">
                Reason the business will see
              </label>
              <textarea
                id="business-note"
                value={note}
                onChange={(e) => setNote(e.target.value)}
                maxLength={300}
                rows={3}
                className="w-full rounded-2xl border border-slate-300 p-3 text-slate-800"
              />
              <div className="flex flex-wrap gap-3">
                <button
                  disabled={saving}
                  onClick={() => submit(decision)}
                  className="rounded-full bg-[#1E2340] px-6 py-3 text-sm font-semibold text-white hover:bg-[#2A3154] disabled:opacity-60"
                >
                  {saving ? "Saving…" : decision === "reject" ? "Reject business" : "Suspend business"}
                </button>
                <button
                  onClick={() => setDecision(null)}
                  className="rounded-full px-6 py-3 text-sm font-semibold text-slate-600 hover:bg-slate-100"
                >
                  Cancel
                </button>
              </div>
            </div>
          ) : (
            <div className="flex flex-wrap gap-3">
              {actions.map((action) =>
                action === "approve" ? (
                  <button
                    key={action}
                    disabled={saving}
                    onClick={() => submit("approve")}
                    className="rounded-full bg-[#1E2340] px-6 py-3 text-sm font-semibold text-white hover:bg-[#2A3154] disabled:opacity-60"
                  >
                    {saving ? "Saving…" : business.status === "suspended" ? "Restore business" : "Approve business"}
                  </button>
                ) : (
                  <button
                    key={action}
                    onClick={() => setDecision(action)}
                    className="rounded-full border border-slate-300 px-6 py-3 text-sm font-semibold text-[#1E2340] hover:bg-slate-50"
                  >
                    {action === "reject" ? "Reject" : "Suspend"}
                  </button>
                )
              )}
            </div>
          )}
          {error ? <p className="mt-4 text-sm font-semibold text-red-700">{error}</p> : null}
        </div>
      ) : null}
    </section>
  );
}
