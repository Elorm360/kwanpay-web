import DashboardHeader from "@/components/admin/DashboardHeader";
import type { AdminUser } from "@/lib/admin-types";

/** Shown to viewers in place of a page about people's money. */
export default function OperatorOnly({
  admin,
  active,
  children,
}: {
  admin: AdminUser;
  active: "wallets" | "alerts";
  children: React.ReactNode;
}) {
  return (
    <main className="min-h-screen bg-[#EDEFF0] px-4 py-10 sm:px-6 sm:py-14">
      <div className="mx-auto max-w-[1500px]">
        <DashboardHeader admin={admin} active={active} />
        <div className="max-w-xl rounded-3xl border border-slate-200 bg-white p-8">
          <h2 className="text-xl font-bold text-[#1E2340]">Operator access needed</h2>
          <p className="mt-3 leading-7 text-slate-600">{children} Ask an admin to change your role.</p>
        </div>
      </div>
    </main>
  );
}
