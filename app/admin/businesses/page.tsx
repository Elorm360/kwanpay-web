import { redirect } from "next/navigation";

import BusinessQueue from "@/components/admin/BusinessQueue";
import DashboardHeader from "@/components/admin/DashboardHeader";
import { getCurrentAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { loadBusinesses } from "@/lib/business-admin";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export const dynamic = "force-dynamic";

export default async function BusinessReviewPage() {
  const admin = await getCurrentAdmin();
  if (!admin) redirect("/admin/login");

  if (!hasAdminRole(admin.role, "operator")) {
    return (
      <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
        <div className="mx-auto max-w-[1500px]">
          <DashboardHeader admin={admin} active="businesses" />
          <div className="max-w-xl rounded-3xl border border-slate-200 bg-white p-8">
            <h2 className="text-xl font-bold text-[#1E2340]">Operator access needed</h2>
            <p className="mt-3 leading-7 text-slate-600">
              Approving businesses lets them receive payments, so it is limited
              to operators and above. Ask an admin to change your role.
            </p>
          </div>
        </div>
      </main>
    );
  }

  let businesses;
  try {
    businesses = await loadBusinesses(getSupabaseAdmin());
  } catch (error) {
    console.error("BUSINESS QUEUE LOAD ERROR:", error);
    return (
      <main className="min-h-screen bg-[#EDEFF0] px-6 py-20">
        <div className="mx-auto max-w-2xl rounded-3xl border border-red-200 bg-white p-10">
          <h1 className="text-2xl font-black text-[#1E2340]">Business review is not ready</h1>
          <p className="mt-4 leading-7 text-slate-600">
            Apply the latest Supabase migrations, then refresh this page.
          </p>
        </div>
      </main>
    );
  }

  const pending = businesses.filter((b) => b.status === "pending").length;

  return (
    <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
      <div className="mx-auto max-w-[1500px]">
        <DashboardHeader admin={admin} active="businesses" pendingBusinesses={pending} />
        <BusinessQueue initialBusinesses={businesses} />
      </div>
    </main>
  );
}
