import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { businessReviewSchema } from "@/lib/business-admin";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

const UUID = /^[0-9a-f-]{36}$/i;

/**
 * Approve, reject or suspend a business. The database function checks the
 * reviewer is an active operator or above, that the change is allowed from
 * the current status, and records who decided and when. An approved
 * business gets its Stellar receiving wallet the next time its owner opens
 * the business portal.
 */
export async function POST(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  const admin = await getCurrentAdmin("operator");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const { id } = await params;
  if (!UUID.test(id)) {
    return NextResponse.json({ error: "Business not found." }, { status: 404 });
  }

  const result = businessReviewSchema.safeParse(await request.json().catch(() => null));
  if (!result.success) {
    return NextResponse.json(
      { error: result.error.issues[0]?.message ?? "Invalid review." },
      { status: 400 }
    );
  }

  const { data, error } = await getSupabaseAdmin().rpc("admin_review_business", {
    p_admin_id: admin.id,
    p_business_id: id,
    p_decision: result.data.decision,
    p_note: result.data.note || null,
  });

  if (error) {
    // P0001 messages come from our own checks and are safe to show.
    const known = error.code === "P0001";
    if (!known) console.error("BUSINESS REVIEW ERROR:", error);
    return NextResponse.json(
      { error: known ? error.message : "Unable to save the decision." },
      { status: known ? 409 : 500 }
    );
  }

  return NextResponse.json({
    business: {
      id: data.id,
      status: data.status,
      review_note: data.review_note,
      reviewed_at: data.reviewed_at,
    },
  });
}
