import OverviewView from "@/components/admin/OverviewView";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import { loadOverview } from "@/lib/admin-overview";
import { hasAdminRole } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

function greeting(now: Date) {
  const hour = now.getUTCHours();
  return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening";
}

export default async function OverviewPage() {
  const admin = await requireAdmin();
  const now = new Date();
  const data = await loadOverview(getSupabaseAdmin(), hasAdminRole(admin.role, "operator"), now);
  return (
    <>
      <PageHeader title={`${greeting(now)}, ${admin.display_name}`}>
        {now.toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long", timeZone: "UTC" })}
      </PageHeader>
      <OverviewView data={data} />
    </>
  );
}
