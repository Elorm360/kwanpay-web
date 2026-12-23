import type { Metadata } from "next";
import Link from "next/link";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { alertBanner, loadStatus } from "@/lib/system-alerts";

export const metadata: Metadata = {
  title: "Admin",
  robots: { index: false, follow: false },
};

/** Only for signed-in operators and up, and never in the way of a page. */
async function currentBanner(): Promise<string | null> {
  if (!(await getCurrentAdmin("operator"))) return null;
  try {
    const { open, monitors } = await loadStatus(getSupabaseAdmin());
    return alertBanner(open, monitors);
  } catch (error) {
    console.error("ALERT BANNER ERROR:", error);
    return "KwanPay's own checks could not be read.";
  }
}

export default async function AdminLayout({ children }: { children: React.ReactNode }) {
  const banner = await currentBanner();
  return (
    <>
      {banner ? (
        <div
          role="alert"
          className="flex flex-wrap items-center justify-center gap-x-4 gap-y-1 bg-red-700 px-4 py-3 text-center text-sm font-semibold text-white"
        >
          {banner}
          <Link href="/admin/alerts" className="underline">
            See alerts
          </Link>
        </div>
      ) : null}
      {children}
    </>
  );
}
