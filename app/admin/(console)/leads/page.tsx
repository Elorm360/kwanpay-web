import LeadsView from "@/components/admin/LeadsView";
import { PageHeader } from "@/components/admin/ui";
import { requireAdmin } from "@/lib/admin-auth";
import type { AdminUser, LeadRecord } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export default async function LeadsPage() {
  const admin = await requireAdmin();
  const supabase = getSupabaseAdmin();
  const [leads, admins] = await Promise.all([
    supabase.from("leads").select("*").order("created_at", { ascending: false }).limit(1000),
    supabase
      .from("admin_users")
      .select("id, email, display_name, role, is_active, last_login_at, created_at")
      .order("created_at"),
  ]);
  if (leads.error) throw leads.error;
  if (admins.error) throw admins.error;

  return (
    <>
      <PageHeader title="Leads">People who joined early access or asked for a demo on the website.</PageHeader>
      <LeadsView
        initialLeads={leads.data as LeadRecord[]}
        admins={admins.data as AdminUser[]}
        currentAdmin={admin}
        now={new Date().toISOString()}
      />
    </>
  );
}
