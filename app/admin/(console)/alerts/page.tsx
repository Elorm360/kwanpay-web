import AlertRecipients from "@/components/admin/AlertRecipients";
import AlertsView from "@/components/admin/AlertsView";
import OperatorOnly from "@/components/admin/OperatorOnly";
import SecurityEmails from "@/components/admin/SecurityEmails";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { securityCheckPath } from "@/lib/security-check";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { loadAlertsPage } from "@/lib/system-alerts";

export default async function AlertsPage() {
  const admin = await requireAdmin();
  if (!hasAdminRole(admin.role, "operator")) {
    return <OperatorOnly title="Alerts">Alerts can name people&apos;s payments.</OperatorOnly>;
  }
  const data = await loadAlertsPage(getSupabaseAdmin());
  const canEdit = hasAdminRole(admin.role, "admin");
  const securityPath = canEdit ? securityCheckPath() : null;

  return (
    <>
      <PageHeader title="Alerts">What is broken, what is being watched, and who is told.</PageHeader>
      <div className="grid items-start gap-6 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <AlertsView open={data.open} past={data.past} monitors={data.monitors} />
        <div className="grid gap-6">
          <AlertRecipients recipients={data.recipients} canEdit={canEdit} />
          {securityPath ? <SecurityEmails path={securityPath} /> : null}
        </div>
      </div>
    </>
  );
}
