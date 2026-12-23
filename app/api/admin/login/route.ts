import { cookies } from "next/headers";
import { NextResponse } from "next/server";
import { z } from "zod";

import {
  ADMIN_SESSION_COOKIE,
  ADMIN_SESSION_MAX_AGE_SECONDS,
  createAdminSessionToken,
} from "@/lib/admin-session";
import { secondStep, TWO_STEP_METHODS, type SecondStep } from "@/lib/admin-two-step";
import type { AdminUser } from "@/lib/admin-types";
import {
  LOGIN_MAX_FAILURES,
  LOGIN_WINDOW_SECONDS,
  clearLoginLimit,
  hitRateLimit,
  peekLoginLimit,
  recordLoginFailure,
} from "@/lib/shared-rate-limit";
import { getClientIp } from "@/lib/client-ip";
import { getSupabase } from "@/lib/supabase";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";

function tooManyAttempts(retryAfterSeconds: number) {
  return NextResponse.json(
    { success: false, error: "Too many attempts. Try again later." },
    {
      status: 429,
      headers: { "Retry-After": String(retryAfterSeconds) },
    }
  );
}

const loginSchema = z.object({
  email: z.string().trim().email().transform((value) => value.toLowerCase()),
  password: z.string().min(1).max(256),
  // The second step repeats the password, so nothing is kept in between.
  method: z.enum(TWO_STEP_METHODS).optional(),
  code: z.string().trim().regex(/^\d{6}$/).optional(),
  recoveryCode: z.string().trim().min(1).max(64).optional(),
});

export async function POST(req: Request) {
  const ipKey = `ip:${getClientIp(req.headers)}`;
  const ipLimit = await peekLoginLimit(ipKey);

  if (ipLimit.limited) {
    return tooManyAttempts(ipLimit.retryAfterSeconds);
  }

  const result = loginSchema.safeParse(await req.json().catch(() => null));
  if (!result.success) {
    return NextResponse.json(
      { success: false, error: "Check what you typed and try again." },
      { status: 400 }
    );
  }

  // Also limit per account so rotating IPs cannot brute-force one admin.
  const emailKey = `email:${result.data.email}`;
  const emailLimit = await peekLoginLimit(emailKey);
  if (emailLimit.limited) {
    return tooManyAttempts(emailLimit.retryAfterSeconds);
  }
  const recordFailure = () =>
    Promise.all([recordLoginFailure(ipKey), recordLoginFailure(emailKey)]);

  const sessionSecret = process.env.ADMIN_SESSION_SECRET;

  if (!sessionSecret || sessionSecret.length < 32) {
    return NextResponse.json(
      { success: false, error: "Admin authentication is not configured." },
      { status: 503 }
    );
  }

  const supabaseAdmin = getSupabaseAdmin();
  const profileResult = await supabaseAdmin
    .from("admin_users")
    .select(
      "id, email, display_name, role, is_active, last_login_at, created_at"
    )
    .eq("email", result.data.email)
    .maybeSingle();
  let profile = profileResult.data;
  const profileError = profileResult.error;

  if (profileError) {
    console.error("ADMIN PROFILE LOOKUP ERROR:", profileError);
    return NextResponse.json(
      { success: false, error: "Apply the admin CRM database migration first." },
      { status: 503 }
    );
  }

  if (!profile && process.env.ADMIN_PASSWORD === result.data.password) {
    const { count, error: countError } = await supabaseAdmin
      .from("admin_users")
      .select("id", { count: "exact", head: true });

    if (countError) {
      return NextResponse.json(
        { success: false, error: "Unable to check administrator setup." },
        { status: 503 }
      );
    }

    if (count === 0) {
      const { data: listedUsers, error: listError } =
        await supabaseAdmin.auth.admin.listUsers({
          page: 1,
          perPage: 1000,
        });

      if (listError) {
        return NextResponse.json(
          { success: false, error: "Unable to check existing accounts." },
          { status: 503 }
        );
      }

      let authUser = listedUsers.users.find(
        (user) => user.email?.toLowerCase() === result.data.email
      );
      let createdNewUser = false;

      if (authUser) {
        const { data: updated, error: updateError } =
          await supabaseAdmin.auth.admin.updateUserById(authUser.id, {
            password: result.data.password,
            email_confirm: true,
          });

        if (updateError) {
          return NextResponse.json(
            { success: false, error: "Unable to prepare the owner account." },
            { status: 500 }
          );
        }
        authUser = updated.user;
      } else {
        const { data: created, error: createError } =
          await supabaseAdmin.auth.admin.createUser({
            email: result.data.email,
            password: result.data.password,
            email_confirm: true,
          });

        if (createError || !created.user) {
          return NextResponse.json(
            { success: false, error: "Unable to create the owner account." },
            { status: 500 }
          );
        }
        authUser = created.user;
        createdNewUser = true;
      }

      if (authUser) {
        const displayName = result.data.email.split("@")[0];
        const { data: bootstrapped, error: bootstrapError } = await supabaseAdmin
          .from("admin_users")
          .insert({
            id: authUser.id,
            email: result.data.email,
            display_name: displayName,
            role: "owner",
          })
          .select(
            "id, email, display_name, role, is_active, last_login_at, created_at"
          )
          .single();

        if (bootstrapError) {
          if (createdNewUser) {
            await supabaseAdmin.auth.admin.deleteUser(authUser.id);
          }
          return NextResponse.json(
            { success: false, error: "Unable to create the first owner." },
            { status: 500 }
          );
        }

        profile = bootstrapped;
      }
    }
  }

  const supabase = getSupabase();
  const { data: authData, error: authError } =
    await supabase.auth.signInWithPassword({
      email: result.data.email,
      password: result.data.password,
    });

  if (
    authError ||
    !authData.user ||
    !profile ||
    profile.id !== authData.user.id ||
    !profile.is_active
  ) {
    await recordFailure();
    return NextResponse.json(
      { success: false, error: "Incorrect email or password." },
      { status: 401 }
    );
  }

  const admin = profile as AdminUser;

  // Tries are counted before they are checked, so sending many at once
  // gains nothing. A password reset does not clear this count.
  const codeKey = `two-step:${admin.id}`;
  if (result.data.code || result.data.recoveryCode) {
    const tries = await hitRateLimit(codeKey, LOGIN_MAX_FAILURES, LOGIN_WINDOW_SECONDS);
    if (tries.limited) return tooManyAttempts(tries.retryAfterSeconds);
  }

  let second: SecondStep;
  try {
    second = await secondStep(supabase, supabaseAdmin, admin, result.data, async () => {
      const sends = await hitRateLimit(`two-step-email:${admin.id}`, LOGIN_MAX_FAILURES, LOGIN_WINDOW_SECONDS);
      return !sends.limited;
    });
  } catch (error) {
    console.error("ADMIN SECOND STEP ERROR:", error);
    return NextResponse.json(
      { success: false, error: "The second step is not working. Try again." },
      { status: 503 }
    );
  } finally {
    // This Supabase session has done its job; do not leave it usable.
    await supabase.auth.signOut({ scope: "local" }).catch(() => undefined);
  }

  if (second.step === "busy") return tooManyAttempts(LOGIN_WINDOW_SECONDS);
  if (second.step === "wrong") {
    await recordLoginFailure(ipKey);
    return NextResponse.json(
      { success: false, error: "That code is wrong or has expired." },
      { status: 401 }
    );
  }
  if (second.step !== "done") {
    return NextResponse.json(
      { success: true, ...second },
      { headers: { "Cache-Control": "no-store" } }
    );
  }

  await Promise.all([ipKey, emailKey, codeKey].map(clearLoginLimit));
  await supabaseAdmin
    .from("admin_users")
    .update({ last_login_at: new Date().toISOString() })
    .eq("id", admin.id);

  const token = await createAdminSessionToken(sessionSecret, {
    adminId: admin.id,
    email: admin.email,
    displayName: admin.display_name,
    role: admin.role,
    twoStep: true,
  });
  const cookieStore = await cookies();

  cookieStore.set(ADMIN_SESSION_COOKIE, token, {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "strict",
    path: "/",
    maxAge: ADMIN_SESSION_MAX_AGE_SECONDS,
  });

  return NextResponse.json(
    { success: true, ...second },
    { headers: { "Cache-Control": "no-store" } }
  );
}