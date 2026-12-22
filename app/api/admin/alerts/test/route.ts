import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

/** Send a test alert to everyone on the list. */
export async function POST() {
  const admin = await getCurrentAdmin("admin");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const { error } = await getSupabaseAdmin().rpc("admin_send_test_alert", { p_admin_id: admin.id });
  if (error) {
    const known = error.code === "P0001";
    if (!known) console.error("TEST ALERT ERROR:", error);
    return NextResponse.json(
      { error: known ? `${error.message}.` : "The test could not be sent. Try again." },
      { status: known ? 409 : 500 },
    );
  }
  return NextResponse.json({ ok: true });
}
