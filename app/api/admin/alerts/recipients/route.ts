import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { alertRecipientSchema } from "@/lib/system-alerts";

/** Add someone to the alert list, or take them off. */
export async function POST(request: Request) {
  const admin = await getCurrentAdmin("admin");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const result = alertRecipientSchema.safeParse(await request.json().catch(() => null));
  if (!result.success) {
    return NextResponse.json({ error: result.error.issues[0]?.message ?? "Invalid request." }, { status: 400 });
  }

  const { error } = await getSupabaseAdmin().rpc("admin_set_alert_recipient", {
    p_admin_id: admin.id,
    p_email: result.data.email,
    p_on: result.data.on,
  });
  if (error) {
    // P0001 messages come from our own checks and are safe to show.
    const known = error.code === "P0001";
    if (!known) console.error("ALERT RECIPIENT ERROR:", error);
    return NextResponse.json(
      { error: known ? `${error.message}.` : "Unable to save. Try again." },
      { status: known ? 409 : 500 },
    );
  }
  return NextResponse.json({ ok: true });
}
