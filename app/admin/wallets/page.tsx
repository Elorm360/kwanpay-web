import { redirect } from "next/navigation";

import DashboardHeader from "@/components/admin/DashboardHeader";
import LedgerCheckCard from "@/components/admin/LedgerCheckCard";
import OperatorOnly from "@/components/admin/OperatorOnly";
import WalletSearch from "@/components/admin/WalletSearch";
import { getCurrentAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { findWallets, latestLedgerCheck } from "@/lib/wallet-admin";

export const dynamic = "force-dynamic";

export default async function WalletsPage() {
  const admin = await getCurrentAdmin();
  if (!admin) redirect("/admin/login");
  if (!hasAdminRole(admin.role, "operator")) {
    return (
      <OperatorOnly admin={admin} active="wallets">
        Wallets show people&apos;s names and money, so they are limited to operators and above.
      </OperatorOnly>
    );
  }

  let wallets, check;
  try {
    const supabase = getSupabaseAdmin();
    [wallets, check] = await Promise.all([findWallets(supabase, ""), latestLedgerCheck(supabase)]);
  } catch (error) {
    console.error("WALLETS LOAD ERROR:", error);
    return (
      <main className="min-h-screen bg-[#EDEFF0] px-6 py-20">
        <div className="mx-auto max-w-2xl rounded-3xl border border-red-200 bg-white p-10">
          <h1 className="text-2xl font-black text-[#1E2340]">Wallets are not ready</h1>
          <p className="mt-4 leading-7 text-slate-600">
            Apply the latest Supabase migrations, then refresh this page.
          </p>
        </div>
      </main>
    );
  }

  return (
    <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
      <div className="mx-auto max-w-[1500px]">
        <DashboardHeader admin={admin} active="wallets" />
        <div className="grid items-start gap-6 lg:grid-cols-[2fr_1fr]">
          <WalletSearch initialWallets={wallets} />
          <LedgerCheckCard check={check} />
        </div>
      </div>
    </main>
  );
}
