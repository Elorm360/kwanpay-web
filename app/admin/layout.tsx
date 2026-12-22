import type { Metadata } from "next";
import Link from "next/link";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { latestLedgerCheck, ledgerAlert, type LedgerAlert } from "@/lib/wallet-admin";

export const metadata: Metadata = {
  title: "Admin",
  robots: { index: false, follow: false },
};

/** Only for signed-in operators and up, and never in the way of a page. */
async function currentAlert(): Promise<LedgerAlert | null> {
  if (!(await getCurrentAdmin("operator"))) return null;
  try {
    return ledgerAlert(await latestLedgerCheck(getSupabaseAdmin()));
  } catch (error) {
    console.error("LEDGER ALERT ERROR:", error);
    return { tone: "overdue", message: "The last check of the books could not be read." };
  }
}

export default async function AdminLayout({ children }: { children: React.ReactNode }) {
  const alert = await currentAlert();
  return (
    <>
      {alert ? (
        <div
          role="alert"
          className={`flex flex-wrap items-center justify-center gap-x-4 gap-y-1 px-4 py-3 text-center text-sm font-semibold ${
            alert.tone === "problem" ? "bg-red-700 text-white" : "bg-[#D98E3B] text-[#1E2340]"
          }`}
        >
          {alert.message}
          <Link href="/admin/wallets" className="underline">
            See the check
          </Link>
        </div>
      ) : null}
      {children}
    </>
  );
}
