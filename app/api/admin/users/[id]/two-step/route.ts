import { NextResponse } from "next/server";
import { z } from "zod";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

/** Remove an admin's authenticator, so they set up a new one next sign-in. */
export async function DELETE(_request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await getCurrentAdmin("owner");
  if (!admin) {
    return NextResponse.json({ error: "Owner access required." }, { status: 403 });
  }
  const id = z.string().uuid().safeParse((await params).id);
  if (!id.success) {
    return NextResponse.json({ error: "Administrator not found." }, { status: 404 });
  }

  const { error } = await getSupabaseAdmin().rpc("admin_reset_two_step", {
    p_actor_id: admin.id,
    p_admin_id: id.data,
  });
  if (error) {
    const known = error.code === "P0001";
    if (!known) console.error("TWO-STEP RESET ERROR:", error);
    return NextResponse.json(
      { error: known ? `${error.message}.` : "Unable to reset. Try again." },
      { status: known ? 409 : 500 },
    );
  }
  return NextResponse.json({ ok: true });
}
