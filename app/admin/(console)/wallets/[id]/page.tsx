import { notFound } from "next/navigation";

import OperatorOnly from "@/components/admin/OperatorOnly";
import WalletView from "@/components/admin/WalletView";
import { requireAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { loadWallet } from "@/lib/wallet-admin";

const UUID = /^[0-9a-f-]{36}$/i;

export default async function WalletPage({ params }: { params: Promise<{ id: string }> }) {
  const admin = await requireAdmin();
  if (!hasAdminRole(admin.role, "operator")) {
    return <OperatorOnly title="Wallets">Wallets show people&apos;s names and money.</OperatorOnly>;
  }

  const { id } = await params;
  if (!UUID.test(id)) notFound();
  const wallet = await loadWallet(getSupabaseAdmin(), id);
  if (!wallet) notFound();

  return <WalletView wallet={wallet} canRelease={hasAdminRole(admin.role, "admin")} />;
}
