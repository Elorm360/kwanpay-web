import { redirect } from "next/navigation";

import DashboardHeader from "@/components/admin/DashboardHeader";
import FeedbackList from "@/components/admin/FeedbackList";
import { getCurrentAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { loadFeedback } from "@/lib/feedback-admin";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

export const dynamic = "force-dynamic";

export default async function FeedbackPage() {
  const admin = await getCurrentAdmin();
  if (!admin) redirect("/admin/login");

  // Feedback carries testers' names and emails.
  if (!hasAdminRole(admin.role, "operator")) {
    return (
      <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
        <div className="mx-auto max-w-[1500px]">
          <DashboardHeader admin={admin} active="feedback" />
          <div className="max-w-xl rounded-3xl border border-slate-200 bg-white p-8">
            <h2 className="text-xl font-bold text-[#1E2340]">Operator access needed</h2>
            <p className="mt-3 leading-7 text-slate-600">
              Feedback shows testers&apos; names and emails, so it is limited to
              operators and above. Ask an admin to change your role.
            </p>
          </div>
        </div>
      </main>
    );
  }

  let feedback;
  try {
    feedback = await loadFeedback(getSupabaseAdmin());
  } catch (error) {
    console.error("FEEDBACK LOAD ERROR:", error);
    return (
      <main className="min-h-screen bg-[#EDEFF0] px-6 py-20">
        <div className="mx-auto max-w-2xl rounded-3xl border border-red-200 bg-white p-10">
          <h1 className="text-2xl font-black text-[#1E2340]">Feedback is not ready</h1>
          <p className="mt-4 leading-7 text-slate-600">
            Apply the latest Supabase migrations, then refresh this page.
          </p>
        </div>
      </main>
    );
  }

  const unread = feedback.filter((f) => f.status === "new").length;

  return (
    <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
      <div className="mx-auto max-w-[1500px]">
        <DashboardHeader admin={admin} active="feedback" newFeedback={unread} />
        <FeedbackList initialFeedback={feedback} />
      </div>
    </main>
  );
}
