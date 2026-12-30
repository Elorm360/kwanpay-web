"use client";

import { ChevronLeft, ChevronRight, Download, Search } from "lucide-react";
import { useMemo, useState } from "react";

import { hasAdminRole, LEAD_STATUSES, type AdminUser, type LeadRecord, type LeadStatus } from "@/lib/admin-types";
import { csvCell } from "@/lib/csv";
import LeadPanel from "./LeadPanel";
import LeadsTable, { isOverdue, LEAD_STATUS_LABELS } from "./LeadsTable";
import { button, Card, field, Tabs } from "./ui";

const PAGE_SIZES = [10, 25, 50];

export default function LeadsView({
  initialLeads,
  admins,
  currentAdmin,
  now,
}: {
  initialLeads: LeadRecord[];
  admins: AdminUser[];
  currentAdmin: AdminUser;
  now: string;
}) {
  const [leads, setLeads] = useState(initialLeads);
  const [selectedLead, setSelectedLead] = useState<LeadRecord | null>(null);
  const [filters, setFilters] = useState({ search: "", source: "all", owner: "all", archive: "active" });
  const [status, setStatus] = useState<LeadStatus | "all">("all");
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(PAGE_SIZES[0]);

  function change(next: Partial<typeof filters>) {
    setFilters((current) => ({ ...current, ...next }));
    setPage(1);
  }

  // Everything but the status, so each status shows how many it holds.
  const matching = useMemo(() => {
    const query = filters.search.trim().toLowerCase();
    return leads.filter(
      (lead) =>
        (!query ||
          [lead.full_name, lead.email, lead.country, lead.company, lead.audience_role].some((value) =>
            value?.toLowerCase().includes(query),
          )) &&
        (filters.source === "all" ||
          (filters.source === "both"
            ? lead.sources.includes("waitlist") && lead.sources.includes("demo")
            : lead.sources.includes(filters.source as "waitlist" | "demo"))) &&
        (filters.owner === "all" ||
          (filters.owner === "unassigned" ? !lead.assigned_admin_id : lead.assigned_admin_id === filters.owner)) &&
        (filters.archive === "all" || (filters.archive === "archived") === Boolean(lead.archived_at)),
    );
  }, [filters, leads]);
  const filtered = status === "all" ? matching : matching.filter((lead) => lead.status === status);
  const overdue = leads.filter((lead) => !lead.archived_at && isOverdue(lead, now)).length;

  const pageCount = Math.max(1, Math.ceil(filtered.length / pageSize));
  const currentPage = Math.min(page, pageCount);
  const first = (currentPage - 1) * pageSize;
  const visible = filtered.slice(first, first + pageSize);

  function updateLead(updated: LeadRecord) {
    setLeads((current) => current.map((lead) => (lead.id === updated.id ? updated : lead)));
    setSelectedLead(updated);
  }

  function removeLead(id: string) {
    setLeads((current) => current.filter((lead) => lead.id !== id));
    setSelectedLead(null);
  }

  function exportCsv() {
    const headers = [
      "Name", "Email", "Country", "Audience", "Sources", "Status", "Priority", "Owner", "Follow up", "Created", "Notes",
    ];
    const ownerNames = new Map(admins.map((admin) => [admin.id, admin.display_name]));
    const rows = filtered.map((lead) => [
      lead.full_name,
      lead.email,
      lead.country,
      lead.audience_role,
      lead.sources.join(" + "),
      lead.status,
      lead.priority,
      lead.assigned_admin_id ? ownerNames.get(lead.assigned_admin_id) ?? "" : "",
      lead.follow_up_at ?? "",
      lead.created_at,
      lead.internal_notes ?? "",
    ]);
    const csv = [headers, ...rows].map((row) => row.map(csvCell).join(",")).join("\n");
    const url = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
    const anchor = document.createElement("a");
    anchor.href = url;
    anchor.download = `kwanpay-leads-${now.slice(0, 10)}.csv`;
    anchor.click();
    URL.revokeObjectURL(url);
  }

  return (
    <>
      {overdue ? (
        <p className="mb-6 rounded-xl bg-red-50 px-4 py-3 text-sm font-semibold text-red-700">
          {overdue === 1 ? "1 follow-up is overdue. It is marked in red." : `${overdue} follow-ups are overdue. They are marked in red.`}
        </p>
      ) : null}
      <Card className="!p-0">
        <div className="space-y-4 border-b border-line p-4 sm:p-6">
          <div className="flex flex-wrap gap-3">
            <label className="relative min-w-0 flex-1 basis-64">
              <span className="sr-only">Search leads</span>
              <Search aria-hidden className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
              <input
                type="search"
                value={filters.search}
                onChange={(event) => change({ search: event.target.value })}
                placeholder="Name, email, company or country"
                className={`${field} w-full !pl-10`}
              />
            </label>
            <select
              value={filters.source}
              onChange={(event) => change({ source: event.target.value })}
              aria-label="Where they came from"
              className={`${field} max-sm:w-full`}
            >
              <option value="all">From anywhere</option>
              <option value="waitlist">Early access</option>
              <option value="demo">Demo request</option>
              <option value="both">Both</option>
            </select>
            <select
              value={filters.owner}
              onChange={(event) => change({ owner: event.target.value })}
              aria-label="Who looks after them"
              className={`${field} max-sm:w-full`}
            >
              <option value="all">Any owner</option>
              <option value="unassigned">No owner</option>
              {admins
                .filter((admin) => admin.is_active)
                .map((admin) => (
                  <option key={admin.id} value={admin.id}>{admin.display_name}</option>
                ))}
            </select>
            <select
              value={filters.archive}
              onChange={(event) => change({ archive: event.target.value })}
              aria-label="Active or archived"
              className={`${field} max-sm:w-full`}
            >
              <option value="active">Active</option>
              <option value="archived">Archived</option>
              <option value="all">Active and archived</option>
            </select>
            <button type="button" onClick={exportCsv} disabled={!filtered.length} className={`${button.secondary} max-sm:w-full`}>
              <Download aria-hidden className="size-4" />
              Export {filtered.length}
            </button>
          </div>
          <Tabs
            label="Status"
            value={status}
            onChange={(next) => {
              setStatus(next);
              setPage(1);
            }}
            tabs={[
              { key: "all" as const, label: "All", count: matching.length },
              ...LEAD_STATUSES.map((key) => ({
                key,
                label: LEAD_STATUS_LABELS[key],
                count: matching.filter((lead) => lead.status === key).length,
              })),
            ]}
          />
        </div>

        <LeadsTable leads={visible} admins={admins} now={now} filtering={leads.length > 0} onSelect={setSelectedLead} />

        {filtered.length > PAGE_SIZES[0] ? (
          <div className="flex flex-wrap items-center justify-between gap-3 border-t border-line px-4 py-3 text-sm text-muted sm:px-6">
            <p aria-live="polite">
              {first + 1} to {Math.min(first + pageSize, filtered.length)} of {filtered.length}
            </p>
            <div className="flex items-center gap-2">
              <select
                value={pageSize}
                onChange={(event) => {
                  setPageSize(Number(event.target.value));
                  setPage(1);
                }}
                aria-label="Leads on a page"
                className={field}
              >
                {PAGE_SIZES.map((size) => (
                  <option key={size} value={size}>{size} a page</option>
                ))}
              </select>
              <button
                type="button"
                aria-label="Previous page"
                disabled={currentPage === 1}
                onClick={() => setPage(currentPage - 1)}
                className={`${button.secondary} !px-3`}
              >
                <ChevronLeft aria-hidden className="size-4" />
              </button>
              <button
                type="button"
                aria-label="Next page"
                disabled={currentPage === pageCount}
                onClick={() => setPage(currentPage + 1)}
                className={`${button.secondary} !px-3`}
              >
                <ChevronRight aria-hidden className="size-4" />
              </button>
            </div>
          </div>
        ) : null}
      </Card>

      {selectedLead ? (
        <LeadPanel
          key={selectedLead.id}
          lead={selectedLead}
          admins={admins}
          canEdit={hasAdminRole(currentAdmin.role, "operator")}
          canDelete={currentAdmin.role === "owner"}
          onClose={() => setSelectedLead(null)}
          onDeleted={removeLead}
          onUpdated={updateLead}
        />
      ) : null}
    </>
  );
}
