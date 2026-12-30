import FeedbackList from "@/components/admin/FeedbackList";
import OperatorOnly from "@/components/admin/OperatorOnly";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { loadFeedback } from "@/lib/feedback-admin";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export default async function FeedbackPage() {
  const admin = await requireAdmin();
  if (!hasAdminRole(admin.role, "operator")) {
    return <OperatorOnly title="Feedback">Feedback shows testers&apos; names and emails.</OperatorOnly>;
  }
  const feedback = await loadFeedback(getSupabaseAdmin());
  return (
    <>
      <PageHeader title="Feedback">What testers report from the app.</PageHeader>
      <FeedbackList initialFeedback={feedback} />
    </>
  );
}
