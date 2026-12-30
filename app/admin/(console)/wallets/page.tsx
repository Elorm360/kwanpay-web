import LedgerCheckCard from "@/components/admin/LedgerCheckCard";
import OperatorOnly from "@/components/admin/OperatorOnly";
import { PageHeader } from "@/components/admin/ui";
import WalletSearch from "@/components/admin/WalletSearch";
import { requireAdmin } from "@/lib/admin-auth";
import { hasAdminRole } from "@/lib/admin-types";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { findWallets, latestLedgerCheck } from "@/lib/wallet-admin";

export default async function WalletsPage() {
  const admin = await requireAdmin();
  if (!hasAdminRole(admin.role, "operator")) {
    return <OperatorOnly title="Wallets">Wallets show people&apos;s names and money.</OperatorOnly>;
  }
  const supabase = getSupabaseAdmin();
  const [wallets, check] = await Promise.all([findWallets(supabase, ""), latestLedgerCheck(supabase)]);
  return (
    <>
      <PageHeader title="Wallets">Look up a wallet, see its money, and put it on hold.</PageHeader>
      <div className="grid items-start gap-6 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <WalletSearch initialWallets={wallets} />
        <LedgerCheckCard check={check} />
      </div>
    </>
  );
}
