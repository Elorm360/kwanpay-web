import { NextResponse } from "next/server";

import { getCurrentAdmin } from "@/lib/admin-auth";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { findWallets, walletSearchSchema } from "@/lib/wallet-admin";

/** A POST, so the names and emails searched for stay out of URLs and logs. */
export async function POST(request: Request) {
  const admin = await getCurrentAdmin("operator");
  if (!admin) {
    return NextResponse.json({ error: "Unauthorized." }, { status: 401 });
  }

  const result = walletSearchSchema.safeParse(await request.json().catch(() => null));
  if (!result.success) {
    return NextResponse.json({ error: "Search with up to 200 characters." }, { status: 400 });
  }

  try {
    return NextResponse.json({ wallets: await findWallets(getSupabaseAdmin(), result.data.query) });
  } catch (error) {
    console.error("WALLET SEARCH ERROR:", error);
    return NextResponse.json({ error: "Unable to search right now." }, { status: 500 });
  }
}
