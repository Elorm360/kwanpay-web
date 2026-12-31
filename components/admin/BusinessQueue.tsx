"use client";

import { Store } from "lucide-react";
import { useMemo, useState } from "react";
import { useRouter } from "next/navigation";

import { Badge, button, Empty, ErrorNote, Fact, field, Tabs, type Tone } from "@/components/admin/ui";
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

const STATUS_TONES: Record<BusinessStatus, Tone> = {
  pending: "wait",
  approved: "good",
  suspended: "bad",
  rejected: "neutral",
};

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
    <div className="grid gap-6 items-start xl:grid-cols-[minmax(0,1fr)_minmax(0,1.6fr)]">
      <section className="rounded-2xl border border-line bg-white p-4 sm:p-6">
        <Tabs label="Status" value={tab} onChange={setTab} tabs={TABS.map((t) => ({ ...t, count: counts[t.key] }))} />

        {visible.length === 0 ? (
          <Empty icon={Store} title={tab === "pending" ? "Nobody is waiting" : "None yet"}>
            {tab === "pending" ? "Businesses that apply on the website show up here." : null}
          </Empty>
        ) : (
          <ul className="mt-6 space-y-2">
            {visible.map((b) => (
              <li key={b.id}>
                <button
                  onClick={() => setSelectedId(b.id)}
                  className={`w-full rounded-2xl border p-4 text-left ${
                    b.id === selectedId
                      ? "border-ink bg-slate-50"
                      : "border-line hover:bg-slate-50"
                  }`}
                >
                  <p className="font-semibold text-ink">{b.display_name}</p>
                  <p className="mt-1 text-sm text-muted">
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
        <section className="hidden rounded-2xl border border-dashed border-slate-300 p-10 text-center text-muted xl:block">
          Pick a business from the list to see its details.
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
            business.receiving_key_source === "owner"
              ? "owner's wallet"
              : business.receiving_key_source === "kwanpay"
                ? "made by KwanPay"
                : "their own"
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
    <section className="rounded-2xl border border-line bg-white p-6 sm:p-8">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <h2 className="text-2xl font-extrabold tracking-tight text-ink">{business.display_name}</h2>
        <Badge tone={STATUS_TONES[business.status]}>{TABS.find((t) => t.key === business.status)?.label}</Badge>
      </div>

      <dl className="mt-6 grid gap-x-8 gap-y-4 sm:grid-cols-2">
        {rows
          .filter(([, value]) => value)
          .map(([label, value]) => (
            <Fact key={label} label={label}>{value}</Fact>
          ))}
      </dl>

      {actions.length > 0 ? (
        <div className="mt-8 border-t border-line pt-6">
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
                className={`${field} w-full`}
              />
              <div className="flex flex-wrap gap-3">
                <button
                  disabled={saving}
                  onClick={() => submit(decision)}
                  className={button.primary}
                >
                  {saving ? "Saving…" : decision === "reject" ? "Reject business" : "Suspend business"}
                </button>
                <button
                  onClick={() => setDecision(null)}
                  className={button.quiet}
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
                    className={button.primary}
                  >
                    {saving ? "Saving…" : business.status === "suspended" ? "Restore business" : "Approve business"}
                  </button>
                ) : (
                  <button
                    key={action}
                    onClick={() => setDecision(action)}
                    className={button.secondary}
                  >
                    {action === "reject" ? "Reject" : "Suspend"}
                  </button>
                )
              )}
            </div>
          )}
          <ErrorNote className="mt-4">{error}</ErrorNote>
        </div>
      ) : null}
    </section>
  );
}
