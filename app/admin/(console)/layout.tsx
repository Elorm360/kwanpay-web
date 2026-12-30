import { TriangleAlert } from "lucide-react";
import Link from "next/link";

import AdminNav from "@/components/admin/AdminNav";
import { requireAdmin } from "@/lib/admin-auth";
import { NO_COUNTS, type NavCounts } from "@/lib/admin-nav";
import { loadNavCounts } from "@/lib/admin-overview";
import { hasAdminRole } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { alertBanner, loadStatus } from "@/lib/system-alerts";

export const dynamic = "force-dynamic";

/** The menu's counts and the warning line. Never in the way of a page. */
async function loadFrame(): Promise<{ counts: NavCounts; banner: string | null }> {
  try {
    const supabase = getSupabaseAdmin();
    const [counts, { open, monitors }] = await Promise.all([loadNavCounts(supabase), loadStatus(supabase)]);
    return { counts: { ...counts, alerts: open.length }, banner: alertBanner(open, monitors) };
  } catch (error) {
    console.error("ADMIN FRAME ERROR:", error);
    return { counts: NO_COUNTS, banner: "KwanPay's own checks could not be read." };
  }
}

export default async function ConsoleLayout({ children }: { children: React.ReactNode }) {
  const admin = await requireAdmin();
  // Counts and alerts are about people's money and documents.
  const { counts, banner } = hasAdminRole(admin.role, "operator")
    ? await loadFrame()
    : { counts: NO_COUNTS, banner: null };

  return (
    <div className="min-h-screen bg-paper lg:pl-64">
      <AdminNav name={admin.display_name} role={admin.role} counts={counts} />
      {banner ? (
        <div role="alert" className="flex items-start gap-3 bg-red-700 px-4 py-3 text-sm font-semibold text-white sm:px-8">
          <TriangleAlert aria-hidden className="mt-0.5 size-4 shrink-0" />
          <p>
            {banner}{" "}
            <Link href="/admin/alerts" className="whitespace-nowrap underline underline-offset-2">
              See alerts
            </Link>
          </p>
        </div>
      ) : null}
      <main className="mx-auto max-w-[1320px] px-4 py-6 sm:px-8 sm:py-10">{children}</main>
    </div>
  );
}
