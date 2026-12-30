import { securityTxt } from "@/lib/security-txt";

// Made fresh for each request, so its end date never passes.
export const dynamic = "force-dynamic";

/** Where security researchers look for how to reach a site (RFC 9116). */
export function GET() {
  return new Response(securityTxt(new Date()), {
    headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "public, s-maxage=86400" },
  });
}
