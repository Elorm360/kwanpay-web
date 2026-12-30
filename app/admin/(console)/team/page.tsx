import OperatorOnly from "@/components/admin/OperatorOnly";
import TeamView from "@/components/admin/TeamView";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import type { AdminUser } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export default async function TeamPage() {
  const admin = await requireAdmin();
  if (admin.role !== "owner") {
    return (
      <OperatorOnly title="Team" needs="Owner">
        Only owners can add admins or change what they can do.
      </OperatorOnly>
    );
  }
  const { data, error } = await getSupabaseAdmin()
    .from("admin_users")
    .select("id, email, display_name, role, is_active, last_login_at, created_at")
    .order("created_at");
  if (error) throw error;
  return (
    <>
      <PageHeader title="Team">Who can open this admin area, and what each person can do.</PageHeader>
      <TeamView currentAdmin={admin} initialUsers={data as AdminUser[]} />
    </>
  );
}
