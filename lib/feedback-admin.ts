import type { SupabaseClient } from "@supabase/supabase-js";
import { z } from "zod";

export const FEEDBACK_KINDS = ["problem", "idea", "other"] as const;
export type FeedbackKind = (typeof FEEDBACK_KINDS)[number];

export const FEEDBACK_KIND_LABELS: Record<FeedbackKind, string> = {
  problem: "Problem",
  idea: "Idea",
  other: "Other",
};

export type FeedbackStatus = "new" | "done";

export type AdminFeedback = {
  id: string;
  user_id: string;
  kind: FeedbackKind;
  message: string;
  screen: string | null;
  app_version: string | null;
  device: string | null;
  status: FeedbackStatus;
  admin_note: string | null;
  created_at: string;
  handled_at: string | null;
  full_name: string | null;
  email: string | null;
};

export const feedbackUpdateSchema = z.object({
  status: z.enum(["new", "done"]),
  note: z.string().trim().max(1000).optional(),
});

/** Feedback from the app, newest first, with the sender's name and email. */
export async function loadFeedback(supabase: SupabaseClient): Promise<AdminFeedback[]> {
  const { data, error } = await supabase
    .from("app_feedback")
    .select(
      "id, user_id, kind, message, screen, app_version, device, status, admin_note, created_at, handled_at"
    )
    .order("created_at", { ascending: false })
    .limit(300);
  if (error) throw error;
  const rows = data ?? [];

  const userIds = [...new Set(rows.map((r) => r.user_id as string))];
  const profileById = new Map<string, { full_name: string | null; email: string | null }>();
  if (userIds.length) {
    const profiles = await supabase
      .from("profiles")
      .select("id, full_name, email")
      .in("id", userIds);
    if (profiles.error) throw profiles.error;
    for (const p of profiles.data ?? []) {
      profileById.set(p.id as string, {
        full_name: (p.full_name as string) ?? null,
        email: (p.email as string) ?? null,
      });
    }
  }

  return rows.map((row) => ({
    ...(row as Omit<AdminFeedback, "full_name" | "email">),
    full_name: profileById.get(row.user_id as string)?.full_name ?? null,
    email: profileById.get(row.user_id as string)?.email ?? null,
  }));
}
