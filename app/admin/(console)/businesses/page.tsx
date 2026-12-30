import BusinessQueue from "@/components/admin/BusinessQueue";
import OperatorOnly from "@/components/admin/OperatorOnly";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { loadBusinesses } from "@/lib/business-admin";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export default async function BusinessReviewPage() {
  const admin = await requireAdmin();
  if (!hasAdminRole(admin.role, "operator")) {
    return <OperatorOnly title="Businesses">Approving a business lets it receive payments.</OperatorOnly>;
  }
  const businesses = await loadBusinesses(getSupabaseAdmin());
  return (
    <>
      <PageHeader title="Businesses">Approve tourism businesses so they can take payments.</PageHeader>
      <BusinessQueue initialBusinesses={businesses} />
    </>
  );
}
