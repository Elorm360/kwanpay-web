import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

/** Check the books now, instead of waiting for tonight. */
export async function POST() {
  const admin = await getCurrentAdmin("operator");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const { error } = await getSupabaseAdmin().rpc("run_ledger_check", { p_admin_id: admin.id });
  if (error) {
    console.error("LEDGER CHECK ERROR:", error);
    return NextResponse.json({ error: "The check could not run. Try again." }, { status: 500 });
  }
  return NextResponse.json({ ok: true });
}
