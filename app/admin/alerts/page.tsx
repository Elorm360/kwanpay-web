import { redirect } from "next/navigation";

import AlertRecipients from "@/components/admin/AlertRecipients";
import AlertsView from "@/components/admin/AlertsView";
import DashboardHeader from "@/components/admin/DashboardHeader";
import OperatorOnly from "@/components/admin/OperatorOnly";
import SecurityEmails from "@/components/admin/SecurityEmails";
import { getCurrentAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { securityCheckPath } from "@/lib/security-check";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { loadAlertsPage } from "@/lib/system-alerts";

export const dynamic = "force-dynamic";

export default async function AlertsPage() {
  const admin = await getCurrentAdmin();
  if (!admin) redirect("/admin/login");
  if (!hasAdminRole(admin.role, "operator")) {
    return (
      <OperatorOnly admin={admin} active="alerts">
        Alerts can name people&apos;s payments, so they are limited to operators and above.
      </OperatorOnly>
    );
  }

  const data = await loadAlertsPage(getSupabaseAdmin()).catch((error) => {
    console.error("ALERTS LOAD ERROR:", error);
    return null;
  });
  if (!data) {
    return (
      <main className="min-h-screen bg-[#EDEFF0] px-6 py-20">
        <div className="mx-auto max-w-2xl rounded-3xl border border-red-200 bg-white p-10">
          <h1 className="text-2xl font-black text-[#1E2340]">Alerts are not ready</h1>
          <p className="mt-4 leading-7 text-slate-600">
            Apply the latest Supabase migrations, then refresh this page.
          </p>
        </div>
      </main>
    );
  }

  const securityPath = hasAdminRole(admin.role, "admin") ? securityCheckPath() : null;

  return (
    <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
      <div className="mx-auto max-w-[1500px]">
        <DashboardHeader admin={admin} active="alerts" />
        <div className="grid items-start gap-6 lg:grid-cols-[2fr_1fr]">
          <AlertsView open={data.open} past={data.past} monitors={data.monitors} />
          <div className="grid gap-6">
            <AlertRecipients recipients={data.recipients} canEdit={hasAdminRole(admin.role, "admin")} />
            {securityPath ? <SecurityEmails path={securityPath} /> : null}
          </div>
        </div>
      </div>
    </main>
  );
}
