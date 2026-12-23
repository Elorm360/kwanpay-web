import { notFound, redirect } from "next/navigation";

import DashboardHeader from "@/components/admin/DashboardHeader";
import OperatorOnly from "@/components/admin/OperatorOnly";
import WalletView from "@/components/admin/WalletView";
import { getCurrentAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { loadWallet } from "@/lib/wallet-admin";

export const dynamic = "force-dynamic";

const UUID = /^[0-9a-f-]{36}$/i;

export default async function WalletPage({ params }: { params: Promise<{ id: string }> }) {
  const admin = await getCurrentAdmin();
  if (!admin) redirect("/admin/login");
  if (!hasAdminRole(admin.role, "operator")) {
    return (
      <OperatorOnly admin={admin} active="wallets">
        Wallets show people&apos;s names and money, so they are limited to operators and above.
      </OperatorOnly>
    );
  }

  const { id } = await params;
  if (!UUID.test(id)) notFound();
  const wallet = await loadWallet(getSupabaseAdmin(), id);
  if (!wallet) notFound();

  return (
    <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
      <div className="mx-auto max-w-[1500px]">
        <DashboardHeader admin={admin} active="wallets" />
        <WalletView wallet={wallet} canRelease={hasAdminRole(admin.role, "admin")} />
      </div>
    </main>
  );
}
