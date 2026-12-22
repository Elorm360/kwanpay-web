import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { walletHoldSchema } from "@/lib/wallet-admin";

const UUID = /^[0-9a-f-]{36}$/i;

/**
 * Put a wallet on hold, or release it. The database function checks the
 * role again (releasing takes an admin or owner) and writes the permanent
 * record in the same step.
 */
export async function POST(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await getCurrentAdmin("operator");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const { id } = await params;
  if (!UUID.test(id)) {
    return NextResponse.json({ error: "Wallet not found." }, { status: 404 });
  }

  const result = walletHoldSchema.safeParse(await request.json().catch(() => null));
  if (!result.success) {
    return NextResponse.json({ error: result.error.issues[0]?.message ?? "Invalid request." }, { status: 400 });
  }

  const { error } = await getSupabaseAdmin().rpc("admin_set_wallet_hold", {
    p_admin_id: admin.id,
    p_wallet_id: id,
    p_hold: result.data.hold,
    p_reason: result.data.reason,
  });
  if (error) {
    // P0001 messages come from our own checks and are safe to show.
    const known = error.code === "P0001";
    if (!known) console.error("WALLET HOLD ERROR:", error);
    return NextResponse.json(
      { error: known ? error.message : "Unable to save. Try again." },
      { status: known ? 409 : 500 },
    );
  }
  return NextResponse.json({ ok: true });
}
