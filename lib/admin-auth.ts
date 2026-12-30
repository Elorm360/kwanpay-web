import "server-only";

import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { cache } from "react";

import {
  ADMIN_SESSION_COOKIE,
  sessionStillValid,
  verifyAdminSessionToken,
} from "./admin-session";
import {
  hasAdminRole,
  type AdminRole,
  type AdminUser,
} from "./admin-types";
import { getSupabaseAdmin } from "./supabaseAdmin";

/** Asked once per page, however many parts of it need to know. */
const loadCurrentAdmin = cache(async (): Promise<AdminUser | null> => {
  const cookieStore = await cookies();
  const session = await verifyAdminSessionToken(
    cookieStore.get(ADMIN_SESSION_COOKIE)?.value,
    process.env.ADMIN_SESSION_SECRET
  );

  if (!session) return null;

  const supabaseAdmin = getSupabaseAdmin();
  const { data, error } = await supabaseAdmin
    .from("admin_users")
    .select(
      "id, email, display_name, role, is_active, last_login_at, created_at, sessions_valid_after"
    )
    .eq("id", session.adminId)
    .maybeSingle();

  if (error || !data || !data.is_active) return null;
  if (!sessionStillValid(session, data.sessions_valid_after)) return null;
  return data as AdminUser;
});

export async function getCurrentAdmin(
  minimumRole: AdminRole = "viewer"
): Promise<AdminUser | null> {
  const admin = await loadCurrentAdmin();
  return admin && hasAdminRole(admin.role, minimumRole) ? admin : null;
}

/** For pages: whoever is signed in, or off to the sign-in page. */
export async function requireAdmin(): Promise<AdminUser> {
  const admin = await getCurrentAdmin();
  if (!admin) redirect("/admin/login");
  return admin;
}
