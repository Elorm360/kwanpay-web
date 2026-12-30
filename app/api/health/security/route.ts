import { NextResponse } from "next/server";

import { isSecurityCheckKey } from "@/lib/security-check";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { isQuiet, loadStatus } from "@/lib/system-alerts";

export const dynamic = "force-dynamic";

/**
 * For the outside check that emails about break-in attempts. Its address is
 * on the admin alerts page. Anyone without the key is told nothing.
 */
export async function GET(req: Request) {
  const headers = { "Cache-Control": "no-store" };
  if (!isSecurityCheckKey(new URL(req.url).searchParams.get("key"))) {
    return NextResponse.json({ error: "Not found" }, { status: 404, headers });
  }
  let quiet = false;
  try {
    quiet = isQuiet((await loadStatus(getSupabaseAdmin())).open);
  } catch (error) {
    console.error("SECURITY CHECK ERROR:", error);
  }
  return NextResponse.json({ quiet }, { status: quiet ? 200 : 503, headers });
}
