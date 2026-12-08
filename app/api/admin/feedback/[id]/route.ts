import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { feedbackUpdateSchema } from "@/lib/feedback-admin";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

const UUID = /^[0-9a-f-]{36}$/i;

/** Mark feedback done (or new again), with an optional team note. */
export async function PATCH(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  const admin = await getCurrentAdmin("operator");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const { id } = await params;
  if (!UUID.test(id)) {
    return NextResponse.json({ error: "Feedback not found." }, { status: 404 });
  }

  const result = feedbackUpdateSchema.safeParse(await request.json().catch(() => null));
  if (!result.success) {
    return NextResponse.json(
      { error: result.error.issues[0]?.message ?? "Invalid update." },
      { status: 400 }
    );
  }

  const update: Record<string, string | null> = {
    status: result.data.status,
    handled_at: result.data.status === "done" ? new Date().toISOString() : null,
  };
  if (result.data.note !== undefined) update.admin_note = result.data.note || null;

  const { data, error } = await getSupabaseAdmin()
    .from("app_feedback")
    .update(update)
    .eq("id", id)
    .select("id, status, admin_note, handled_at")
    .maybeSingle();

  if (error) {
    console.error("FEEDBACK UPDATE ERROR:", error);
    return NextResponse.json({ error: "Unable to save." }, { status: 500 });
  }
  if (!data) {
    return NextResponse.json({ error: "Feedback not found." }, { status: 404 });
  }
  return NextResponse.json({ feedback: data });
}
