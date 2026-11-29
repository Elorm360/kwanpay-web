import { cookies } from "next/headers";
import { NextResponse } from "next/server";

import {
  ADMIN_SESSION_COOKIE,
  verifyAdminSessionToken,
} from "@/lib/admin-session";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

// Signing out ends this admin's sessions on every device, so a copied
// cookie stops working too.
export async function POST() {
  const cookieStore = await cookies();
  const session = await verifyAdminSessionToken(
    cookieStore.get(ADMIN_SESSION_COOKIE)?.value,
    process.env.ADMIN_SESSION_SECRET
  );
  if (session) {
    const { error } = await getSupabaseAdmin()
      .from("admin_users")
      .update({ sessions_valid_after: new Date().toISOString() })
      .eq("id", session.adminId);
    if (error) console.error("ADMIN LOGOUT REVOKE ERROR:", error.code ?? error.message);
  }
  cookieStore.delete(ADMIN_SESSION_COOKIE);

  return NextResponse.json(
    { success: true },
    { headers: { "Cache-Control": "no-store" } }
  );
}
