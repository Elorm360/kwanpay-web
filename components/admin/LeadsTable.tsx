"use client";

import { UserPlus } from "lucide-react";

import type { AdminUser, LeadRecord, LeadStatus } from "@/lib/admin-types";
import { adminDate } from "@/lib/wallet-admin";
import { Badge, Empty, type Tone } from "./ui";

export const LEAD_STATUS_LABELS: Record<LeadStatus, string> = {
  new: "New",
  contacted: "Contacted",
  qualified: "Qualified",
  nurture: "Keep in touch",
  converted: "Joined",
  closed_lost: "Not going ahead",
};

const STATUS_TONES: Record<LeadStatus, Tone> = {
  new: "info",
  contacted: "wait",
  qualified: "wait",
  nurture: "neutral",
  converted: "good",
  closed_lost: "neutral",
};

export function isOverdue(lead: LeadRecord, now: string): boolean {
  return (
    lead.follow_up_at !== null &&
    new Date(lead.follow_up_at) < new Date(now) &&
    lead.status !== "converted" &&
    lead.status !== "closed_lost"
  );
}

const head = "px-4 py-3 font-semibold first:pl-6 last:pr-6";
const cell = "px-4 py-3.5 first:pl-6 last:pr-6 max-md:block max-md:px-4 max-md:py-0 max-md:first:pl-4";

/** A table on wide screens; the same rows stack into a list on a phone. */
export default function LeadsTable({
  leads,
  admins,
  now,
  filtering,
  onSelect,
}: {
  leads: LeadRecord[];
  admins: AdminUser[];
  now: string;
  filtering: boolean;
  onSelect: (lead: LeadRecord) => void;
}) {
  const ownerNames = new Map(admins.map((admin) => [admin.id, admin.display_name]));
  if (!leads.length) {
    return (
      <Empty icon={UserPlus} title={filtering ? "No leads match" : "No leads yet"}>
        {filtering ? "Try another status, or clear the search." : "People who join early access or ask for a demo show up here."}
      </Empty>
    );
  }

  return (
    <table className="w-full text-left text-sm max-md:block">
      <thead className="border-b border-line text-muted max-md:sr-only">
        <tr>
          {["Lead", "From", "Status", "Owner", "Follow-up", "Added"].map((column) => (
            <th key={column} scope="col" className={head}>{column}</th>
          ))}
        </tr>
      </thead>
      <tbody className="divide-y divide-line max-md:block">
        {leads.map((lead) => {
          const overdue = isOverdue(lead, now);
          return (
            <tr key={lead.id} className="relative transition-colors hover:bg-slate-50 max-md:block max-md:space-y-2 max-md:py-4">
              <td className={cell}>
                {/* The button covers the row, so anywhere on it opens the lead. */}
                <button
                  type="button"
                  onClick={() => onSelect(lead)}
                  className="text-left font-semibold text-ink after:absolute after:inset-0"
                >
                  {lead.full_name}
                </button>
                <span className="block break-all text-muted">{lead.email}</span>
              </td>
              <td className={cell}>
                <span className="flex flex-wrap gap-1">
                  {lead.sources.map((source) => (
                    <Badge key={source}>{source === "waitlist" ? "Early access" : "Demo"}</Badge>
                  ))}
                  {lead.archived_at ? <Badge>Archived</Badge> : null}
                </span>
              </td>
              <td className={cell}>
                <Badge tone={STATUS_TONES[lead.status]}>{LEAD_STATUS_LABELS[lead.status]}</Badge>
              </td>
              <td className={`${cell} text-muted`}>
                <span className="md:hidden">Owner: </span>
                {lead.assigned_admin_id ? ownerNames.get(lead.assigned_admin_id) ?? "Unknown" : "Nobody yet"}
              </td>
              <td className={`${cell} ${overdue ? "font-semibold text-red-700" : "text-muted"} ${lead.follow_up_at ? "" : "max-md:!hidden"}`}>
                <span className="md:hidden">Follow-up: </span>
                {lead.follow_up_at ? `${adminDate(lead.follow_up_at)}${overdue ? ", overdue" : ""}` : "None"}
              </td>
              <td className={`${cell} whitespace-nowrap text-muted`}>
                <span className="md:hidden">Added </span>
                {adminDate(lead.created_at)}
              </td>
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}
