import { NextResponse } from "next/server";

import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { isHealthy, loadStatus } from "@/lib/system-alerts";

export const dynamic = "force-dynamic";

/**
 * For the check that runs outside KwanPay (.github/workflows/health.yml).
 * Public, so it says only whether all is well, never what is wrong.
 */
export async function GET() {
  let ok = false;
  try {
    const { open, monitors } = await loadStatus(getSupabaseAdmin());
    ok = isHealthy(open, monitors);
  } catch (error) {
    console.error("HEALTH CHECK ERROR:", error);
  }
  return NextResponse.json(
    { ok },
    { status: ok ? 200 : 503, headers: { "Cache-Control": ok ? "public, s-maxage=60" : "no-store" } },
  );
}
