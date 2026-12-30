"use client";

import { useEffect, useState } from "react";

import CopyEmail from "@/components/admin/CopyEmail";
import Drawer from "@/components/admin/Drawer";
import { LEAD_STATUS_LABELS } from "@/components/admin/LeadsTable";
import { button, ErrorNote, Fact, field } from "@/components/admin/ui";
import { adminDateTime } from "@/lib/wallet-admin";
import {
  LEAD_PRIORITIES,
  LEAD_STATUSES,
  type AdminUser,
  type LeadAuditEvent,
  type LeadPriority,
  type LeadRecord,
  type LeadStatus,
} from "@/lib/admin-types";

function toLocalDateTime(value: string | null) {
  if (!value) return "";
  const date = new Date(value);
  const offset = date.getTimezoneOffset() * 60_000;
  return new Date(date.getTime() - offset).toISOString().slice(0, 16);
}

async function fetchAuditEvents(
  leadId: string,
): Promise<LeadAuditEvent[] | null> {
  const response = await fetch(`/api/admin/leads/${leadId}/audit`);
  if (!response.ok) return null;
  const data = await response.json();
  return data.events;
}

export default function LeadPanel({
  lead,
  admins,
  canEdit,
  canDelete,
  onClose,
  onDeleted,
  onUpdated,
}: {
  lead: LeadRecord;
  admins: AdminUser[];
  canEdit: boolean;
  canDelete: boolean;
  onClose: () => void;
  onDeleted: (id: string) => void;
  onUpdated: (lead: LeadRecord) => void;
}) {
  const [status, setStatus] = useState<LeadStatus>(lead.status);
  const [priority, setPriority] = useState<LeadPriority>(lead.priority);
  const [owner, setOwner] = useState(lead.assigned_admin_id ?? "");
  const [notes, setNotes] = useState(lead.internal_notes ?? "");
  const [followUp, setFollowUp] = useState(toLocalDateTime(lead.follow_up_at));
  const [events, setEvents] = useState<LeadAuditEvent[]>([]);
  const [saving, setSaving] = useState(false);
  const [managing, setManaging] = useState(false);
  const [deleteConfirmation, setDeleteConfirmation] = useState("");
  const [error, setError] = useState<string | null>(null);

  async function loadAudit() {
    const loaded = await fetchAuditEvents(lead.id);
    if (loaded) setEvents(loaded);
  }

  useEffect(() => {
    // The panel is keyed by lead id, so this runs once per selected lead.
    let cancelled = false;
    void fetchAuditEvents(lead.id).then((loaded) => {
      if (!cancelled && loaded) setEvents(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [lead.id]);

  async function save() {
    setSaving(true);
    setError(null);

    const response = await fetch(`/api/admin/leads/${lead.id}`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        status,
        priority,
        assigned_admin_id: owner || null,
        internal_notes: notes || null,
        follow_up_at: followUp ? new Date(followUp).toISOString() : null,
      }),
    });
    const data = await response.json();

    if (!response.ok) {
      setError(data.error ?? "Unable to save changes.");
      setSaving(false);
      return;
    }

    onUpdated(data.lead);
    await loadAudit();
    setSaving(false);
  }

  async function setArchived(archived: boolean) {
    setManaging(true);
    setError(null);
    const response = await fetch(`/api/admin/leads/${lead.id}/archive`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ archived }),
    });
    const data = await response.json();

    if (!response.ok) {
      setError(
        data.error ?? (archived ? "Unable to archive lead." : "Unable to restore lead.")
      );
      setManaging(false);
      return;
    }

    onUpdated(data.lead);
    await loadAudit();
    setManaging(false);
  }

  async function deleteLead() {
    if (deleteConfirmation !== lead.email) return;

    setManaging(true);
    setError(null);
    const response = await fetch(`/api/admin/leads/${lead.id}`, {
      method: "DELETE",
    });
    const data = await response.json();

    if (!response.ok) {
      setError(data.error ?? "Unable to delete lead.");
      setManaging(false);
      return;
    }

    onDeleted(lead.id);
  }

  return (
    <Drawer
      title={lead.full_name}
      subtitle={
        <>
          <CopyEmail email={lead.email} />
          {lead.archived_at ? <p className="mt-1 text-sm font-semibold text-muted">Archived {adminDateTime(lead.archived_at)}</p> : null}
        </>
      }
      onClose={onClose}
    >
      <dl className="mt-6 grid grid-cols-2 gap-4 rounded-xl bg-slate-50 p-5">
        <Fact label="Country">{lead.country}</Fact>
        <Fact label="Audience">{lead.audience_role}</Fact>
        {lead.company ? <Fact label="Company">{lead.company}</Fact> : null}
        {lead.message ? (
          <div className="col-span-2">
            <dt className="text-sm text-muted">What they wrote</dt>
            <dd className="mt-0.5 whitespace-pre-wrap leading-7 text-ink">{lead.message}</dd>
          </div>
        ) : null}
      </dl>

        <div className="mt-8 space-y-5">
          <div className="grid gap-4 sm:grid-cols-2">
            <label className="text-sm font-semibold text-slate-700">
              Status
              <select
                value={status}
                disabled={!canEdit}
                onChange={(event) => setStatus(event.target.value as LeadStatus)}
                className={`${field} mt-2 w-full font-normal`}
              >
                {LEAD_STATUSES.map((value) => (
                  <option key={value} value={value}>
                    {LEAD_STATUS_LABELS[value]}
                  </option>
                ))}
              </select>
            </label>
            <label className="text-sm font-semibold text-slate-700">
              Priority
              <select
                value={priority}
                disabled={!canEdit}
                onChange={(event) =>
                  setPriority(event.target.value as LeadPriority)
                }
                className={`${field} mt-2 w-full font-normal`}
              >
                {LEAD_PRIORITIES.map((value) => (
                  <option key={value} value={value}>
                    {value[0].toUpperCase() + value.slice(1)}
                  </option>
                ))}
              </select>
            </label>
          </div>

          <label className="block text-sm font-semibold text-slate-700">
            Owner
            <select
              value={owner}
              disabled={!canEdit}
              onChange={(event) => setOwner(event.target.value)}
              className={`${field} mt-2 w-full font-normal`}
            >
              <option value="">Unassigned</option>
              {admins
                .filter((admin) => admin.is_active)
                .map((admin) => (
                  <option key={admin.id} value={admin.id}>
                    {admin.display_name}
                  </option>
                ))}
            </select>
          </label>

          <label className="block text-sm font-semibold text-slate-700">
            Follow-up
            <input
              type="datetime-local"
              value={followUp}
              disabled={!canEdit}
              onChange={(event) => setFollowUp(event.target.value)}
              className={`${field} mt-2 w-full font-normal`}
            />
          </label>

          <label className="block text-sm font-semibold text-slate-700">
            Notes for the team
            <textarea
              rows={5}
              value={notes}
              disabled={!canEdit}
              onChange={(event) => setNotes(event.target.value)}
              placeholder="What you talked about, and what comes next"
              className={`${field} mt-2 w-full resize-y font-normal`}
            />
          </label>

          <ErrorNote>{error}</ErrorNote>
          {canEdit && (
            <button
              type="button"
              disabled={saving}
              onClick={save}
              className={button.primary}
            >
              {saving ? "Saving…" : "Save changes"}
            </button>
          )}
        </div>

        <div className="mt-10 border-t border-line pt-8">
          <h3 className="text-lg font-bold text-ink">Activity history</h3>
          <div className="mt-5 space-y-4">
            {events.map((event) => (
              <div key={event.id} className="border-l-2 border-line pl-4">
                <p className="text-sm font-semibold text-ink first-letter:uppercase">
                  {event.action.replaceAll("_", " ")}
                </p>
                <p className="mt-1 text-sm text-muted">
                  {event.actor_admin_id
                    ? admins.find(
                        (admin) => admin.id === event.actor_admin_id
                      )?.display_name ?? "Former administrator"
                    : "Website submission"}
                  {Object.keys(event.changes).length
                    ? ` · ${Object.keys(event.changes)
                        .map((field) => field.replaceAll("_", " "))
                        .join(", ")}`
                    : ""}
                </p>
                <p className="mt-1 text-sm text-muted">
                  {adminDateTime(event.created_at)}
                </p>
              </div>
            ))}
            {events.length === 0 && (
              <p className="text-sm text-muted">No activity recorded yet.</p>
            )}
          </div>
        </div>

        {canEdit && (
          <div className="mt-10 border-t border-line pt-8">
            <h3 className="text-lg font-bold text-ink">
              {lead.archived_at ? "Bring back this lead" : "Archive this lead"}
            </h3>
            <p className="mt-2 text-sm leading-6 text-muted">
              Archived leads leave the active list. Their history is kept.
            </p>
            <button
              type="button"
              disabled={managing}
              onClick={() => setArchived(!lead.archived_at)}
              className={`${button.secondary} mt-4`}
            >
              {managing
                ? "Saving…"
                : lead.archived_at
                  ? "Bring back"
                  : "Archive"}
            </button>
          </div>
        )}

        {canDelete && (
          <div className="mt-8 rounded-2xl border border-red-200 bg-red-50 p-5">
            <h3 className="font-bold text-red-800">Delete for good</h3>
            <p className="mt-2 text-sm leading-6 text-red-700">
              This removes the lead and their activity history. Enter{" "}
              <strong>{lead.email}</strong> to confirm.
            </p>
            <input
              type="email"
              value={deleteConfirmation}
              onChange={(event) => setDeleteConfirmation(event.target.value)}
              placeholder={lead.email}
              className="mt-4 w-full rounded-xl border border-red-200 bg-white px-4 py-3 text-sm"
            />
            <button
              type="button"
              disabled={managing || deleteConfirmation !== lead.email}
              onClick={deleteLead}
              className={`${button.danger} mt-3`}
            >
              Delete this lead
            </button>
          </div>
        )}
    </Drawer>
  );
}
