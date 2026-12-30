"use client";

import { BadgeCheck } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { useRouter } from "next/navigation";

import { Avatar, Badge, button, Empty, ErrorNote, Fact, field, Tabs, type Tone } from "@/components/admin/ui";
import {
  KYC_DOCUMENT_LABELS,
  KYC_REJECTION_REASONS,
  maskDocumentNumber,
  type KycPhotoLinks,
  type KycStatus,
  type KycSubmission,
} from "@/lib/kyc-admin";

const TIER_NAMES = ["Basic", "Phone verified", "ID verified", "Full"];

const TABS: { key: KycStatus; label: string }[] = [
  { key: "pending", label: "Waiting" },
  { key: "approved", label: "Approved" },
  { key: "rejected", label: "Rejected" },
];

function waited(from: string, now: string) {
  const minutes = Math.max(
    0,
    Math.round((new Date(now).getTime() - new Date(from).getTime()) / 60_000)
  );
  if (minutes < 60) return `${minutes} min`;
  const hours = Math.round(minutes / 60);
  if (hours < 48) return `${hours} h`;
  return `${Math.round(hours / 24)} days`;
}

function formatDate(value: string | null) {
  if (!value) return "";
  return new Intl.DateTimeFormat("en-GB", {
    day: "numeric",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
  }).format(new Date(value));
}

export default function KycQueue({
  initialSubmissions,
  now,
}: {
  initialSubmissions: KycSubmission[];
  now: string;
}) {
  const router = useRouter();
  const [submissions, setSubmissions] = useState(initialSubmissions);
  const [tab, setTab] = useState<KycStatus>("pending");
  const [search, setSearch] = useState("");
  const [selectedId, setSelectedId] = useState<string | null>(
    initialSubmissions.find((s) => s.status === "pending")?.id ?? null
  );

  const counts = useMemo(
    () =>
      Object.fromEntries(
        TABS.map((t) => [
          t.key,
          submissions.filter((s) => s.status === t.key).length,
        ])
      ) as Record<KycStatus, number>,
    [submissions]
  );

  const visible = useMemo(() => {
    const query = search.trim().toLowerCase();
    return submissions.filter(
      (s) =>
        s.status === tab &&
        (!query ||
          [s.full_name, s.email].some((v) => v?.toLowerCase().includes(query)))
    );
  }, [search, submissions, tab]);

  const selected = submissions.find((s) => s.id === selectedId) ?? null;

  function applyDecision(updated: Partial<KycSubmission> & { id: string }) {
    const next = submissions.map((s) =>
      s.id === updated.id
        ? {
            ...s,
            ...updated,
            current_tier:
              updated.status === "approved"
                ? Math.max(s.current_tier, s.target_tier)
                : s.current_tier,
          }
        : s
    );
    setSubmissions(next);
    // Re-render the server header so the waiting count on the tab is right.
    router.refresh();
    // Move straight on to the next person waiting.
    setSelectedId(
      next.find((s) => s.status === "pending" && s.id !== updated.id)?.id ??
        updated.id
    );
  }

  return (
    <div className="grid gap-6 xl:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)]">
      <section className="rounded-2xl border border-line bg-white p-4 sm:p-6">
        <Tabs label="Status" value={tab} onChange={setTab} tabs={TABS.map((t) => ({ ...t, count: counts[t.key] }))} />

        <label className="mt-4 block">
          <span className="sr-only">Search by name or email</span>
          <input
            type="search"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search by name or email"
            className={`${field} w-full`}
          />
        </label>

        {visible.length === 0 ? (
          <Empty icon={BadgeCheck} title={tab === "pending" ? "Nobody is waiting" : "Nothing here yet"}>
            {tab === "pending" ? "IDs sent from the app show up here." : null}
          </Empty>
        ) : (
          <ul className="mt-4 divide-y divide-line">
            {visible.map((s) => (
              <li key={s.id}>
                <button
                  onClick={() => setSelectedId(s.id)}
                  aria-current={s.id === selectedId ? "true" : undefined}
                  className={`flex w-full items-center gap-4 rounded-2xl px-3 py-3 text-left transition-colors ${
                    s.id === selectedId ? "bg-paper" : "hover:bg-slate-50"
                  }`}
                >
                  <Avatar name={s.full_name ?? s.email} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-semibold text-ink">
                      {s.full_name || "No name on profile"}
                    </span>
                    <span className="block truncate text-sm text-muted">
                      {KYC_DOCUMENT_LABELS[s.document_type] ?? s.document_type}{" "}
                      {maskDocumentNumber(s.document_number)}
                    </span>
                  </span>
                  <span className="shrink-0 text-sm text-muted">
                    {s.status === "pending"
                      ? `waiting ${waited(s.created_at, now)}`
                      : formatDate(s.reviewed_at)}
                  </span>
                </button>
              </li>
            ))}
          </ul>
        )}
      </section>

      {selected ? (
        <ReviewPanel
          key={selected.id}
          submission={selected}
          onDecided={applyDecision}
        />
      ) : (
        <section className="hidden rounded-2xl border border-dashed border-slate-300 p-10 text-center text-muted xl:block">
          Pick someone from the list to see their documents.
        </section>
      )}
    </div>
  );
}

type PhotoResult = { photos: KycPhotoLinks } | { error: string };

async function fetchPhotoLinks(submissionId: string): Promise<PhotoResult> {
  const response = await fetch(`/api/admin/kyc/${submissionId}/photos`, {
    cache: "no-store",
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    return { error: data.error ?? "Unable to load the photos." };
  }
  return { photos: data.photos };
}

function ReviewPanel({
  submission,
  onDecided,
}: {
  submission: KycSubmission;
  onDecided: (updated: Partial<KycSubmission> & { id: string }) => void;
}) {
  const [photos, setPhotos] = useState<KycPhotoLinks | null>(null);
  const [photoError, setPhotoError] = useState<string | null>(null);
  const [mode, setMode] = useState<"idle" | "approve" | "reject">("idle");
  const [reason, setReason] = useState<string>(KYC_REJECTION_REASONS[0]);
  const [customReason, setCustomReason] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  function applyPhotoResult(result: PhotoResult) {
    if ("error" in result) setPhotoError(result.error);
    else setPhotos(result.photos);
  }

  async function loadPhotos() {
    setPhotoError(null);
    applyPhotoResult(await fetchPhotoLinks(submission.id));
  }

  useEffect(() => {
    // Links are fetched once per submission; the panel remounts per id.
    let cancelled = false;
    void fetchPhotoLinks(submission.id).then((result) => {
      if (cancelled) return;
      if ("error" in result) setPhotoError(result.error);
      else setPhotos(result.photos);
    });
    return () => {
      cancelled = true;
    };
  }, [submission.id]);

  async function decide(approve: boolean) {
    setSaving(true);
    setError(null);
    const finalReason = reason === "other" ? customReason.trim() : reason;
    const response = await fetch(`/api/admin/kyc/${submission.id}/review`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ approve, reason: approve ? undefined : finalReason }),
    });
    const data = await response.json().catch(() => ({}));
    setSaving(false);
    if (!response.ok) {
      setError(data.error ?? "Unable to save the decision.");
      return;
    }
    onDecided(data.submission);
  }

  const pending = submission.status === "pending";
  const docLabel =
    KYC_DOCUMENT_LABELS[submission.document_type] ?? submission.document_type;

  return (
    <section
      aria-label={`Documents from ${submission.full_name ?? "user"}`}
      className="rounded-2xl border border-line bg-white p-6 sm:p-8"
    >
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div className="min-w-0">
          <h2 className="truncate text-2xl font-extrabold text-ink">
            {submission.full_name || "No name on profile"}
          </h2>
          <p className="mt-1 truncate text-sm text-muted">
            {submission.email ?? "No email"}
          </p>
        </div>
        <Badge tone={STATUS_TONES[submission.status]}>{TABS.find((t) => t.key === submission.status)?.label}</Badge>
      </div>

      <dl className="mt-6 grid gap-4 text-sm sm:grid-cols-3">
        <Fact label="Document">{docLabel}</Fact>
        <Fact label="Number entered"><span className="font-mono">{submission.document_number}</span></Fact>
        <Fact label="Account level">
          {TIER_NAMES[submission.current_tier] ?? submission.current_tier} to{" "}
          {TIER_NAMES[submission.target_tier] ?? submission.target_tier}
        </Fact>
        <Fact label="Sent">{formatDate(submission.created_at)}</Fact>
        {submission.reviewed_at ? (
          <Fact label="Decided">{formatDate(submission.reviewed_at)}</Fact>
        ) : null}
      </dl>

      <div className="mt-8 grid gap-4 sm:grid-cols-3">
        <Photo
          label={submission.document_type === "passport" ? "Photo page" : "Front"}
          src={photos?.front}
        />
        {submission.has_back ? <Photo label="Back" src={photos?.back} /> : null}
        <Photo label="Selfie" src={photos?.selfie} />
      </div>
      {photoError ? (
        <p className="mt-3 text-sm text-red-700">
          {photoError}{" "}
          <button onClick={loadPhotos} className="font-semibold underline">
            Try again
          </button>
        </p>
      ) : (
        <p className="mt-3 text-sm text-muted">
          Photo links expire after five minutes.{" "}
          <button onClick={loadPhotos} className="font-semibold underline">
            Reload photos
          </button>
        </p>
      )}

      {pending ? (
        <>
          <div className="mt-8 rounded-2xl bg-paper p-5 text-sm leading-6 text-slate-700">
            <p className="font-semibold text-ink">Before approving, check</p>
            <ul className="mt-2 list-disc space-y-1 pl-5">
              <li>The name on the ID matches the profile name above.</li>
              <li>The number on the ID matches the number entered.</li>
              <li>The document is in date and every corner is visible.</li>
              <li>The selfie is the same person as the ID photo.</li>
            </ul>
          </div>

          {mode === "reject" ? (
            <fieldset className="mt-6">
              <legend className="text-sm font-semibold text-ink">
                Reason the user will see
              </legend>
              <div className="mt-3 space-y-2">
                {[...KYC_REJECTION_REASONS, "other"].map((option) => (
                  <label
                    key={option}
                    className="flex cursor-pointer items-start gap-3 rounded-xl border border-line p-3 text-sm hover:bg-slate-50"
                  >
                    <input
                      type="radio"
                      name="reason"
                      value={option}
                      checked={reason === option}
                      onChange={() => setReason(option)}
                      className="mt-1"
                    />
                    <span>{option === "other" ? "Something else" : option}</span>
                  </label>
                ))}
              </div>
              {reason === "other" ? (
                <textarea
                  value={customReason}
                  onChange={(e) => setCustomReason(e.target.value)}
                  maxLength={300}
                  rows={3}
                  aria-label="What the user needs to fix"
                  placeholder="Write what the user needs to fix"
                  className={`${field} mt-3 w-full`}
                />
              ) : null}
            </fieldset>
          ) : null}

          <ErrorNote className="mt-4">{error}</ErrorNote>

          <div className="mt-6 flex flex-wrap gap-3">
            {mode === "idle" ? (
              <>
                <button
                  onClick={() => setMode("approve")}
                  className={button.primary}
                >
                  Approve
                </button>
                <button
                  onClick={() => setMode("reject")}
                  className={button.secondary}
                >
                  Reject
                </button>
              </>
            ) : (
              <>
                <button
                  disabled={
                    saving ||
                    (mode === "reject" &&
                      reason === "other" &&
                      customReason.trim().length < 5)
                  }
                  onClick={() => decide(mode === "approve")}
                  className={mode === "approve" ? button.primary : button.danger}
                >
                  {saving
                    ? "Saving…"
                    : mode === "approve"
                      ? `Confirm: raise to ${TIER_NAMES[submission.target_tier]}`
                      : "Confirm rejection"}
                </button>
                <button
                  disabled={saving}
                  onClick={() => {
                    setMode("idle");
                    setError(null);
                  }}
                  className={button.quiet}
                >
                  Cancel
                </button>
              </>
            )}
          </div>
        </>
      ) : submission.rejection_reason ? (
        <p className="mt-8 rounded-2xl bg-red-50 p-4 text-sm text-red-700">
          Told the user: {submission.rejection_reason}
        </p>
      ) : null}
    </section>
  );
}


const STATUS_TONES: Record<KycStatus, Tone> = { pending: "wait", approved: "good", rejected: "bad" };

function Photo({ label, src }: { label: string; src?: string | null }) {
  return (
    <figure className="overflow-hidden rounded-2xl border border-line bg-slate-50">
      <div className="flex aspect-[4/3] items-center justify-center">
        {src ? (
          <a href={src} target="_blank" rel="noreferrer noopener" className="block h-full w-full">
            {/* Signed, expiring storage links: next/image would cache them. */}
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={src}
              alt={`${label} of the ID document`}
              referrerPolicy="no-referrer"
              className="h-full w-full object-contain"
            />
          </a>
        ) : (
          <span className="px-4 text-center text-sm text-muted">
            {src === null
              ? "Photo not available. Reject and ask for a new one."
              : "Loading…"}
          </span>
        )}
      </div>
      <figcaption className="border-t border-line px-3 py-2 text-xs font-semibold text-muted">
        {label}
      </figcaption>
    </figure>
  );
}
