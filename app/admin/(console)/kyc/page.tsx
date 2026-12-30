import KycQueue from "@/components/admin/KycQueue";
import OperatorOnly from "@/components/admin/OperatorOnly";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { loadKycSubmissions } from "@/lib/kyc-queue";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export default async function KycReviewPage() {
  const admin = await requireAdmin();
  // ID documents are personal data: viewers see that the page exists, not
  // anyone's documents.
  if (!hasAdminRole(admin.role, "operator")) {
    return <OperatorOnly title="ID checks">This page shows people&apos;s ID documents.</OperatorOnly>;
  }
  const submissions = await loadKycSubmissions(getSupabaseAdmin());
  return (
    <>
      <PageHeader title="ID checks">Check ID documents and raise account limits.</PageHeader>
      <KycQueue initialSubmissions={submissions} now={new Date().toISOString()} />
    </>
  );
}
