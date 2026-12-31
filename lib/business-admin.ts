import type { SupabaseClient } from "@supabase/supabase-js";
import { z } from "zod";

export const BUSINESS_STATUSES = ["pending", "approved", "rejected", "suspended"] as const;
export type BusinessStatus = (typeof BUSINESS_STATUSES)[number];

export const BUSINESS_CATEGORY_LABELS: Record<string, string> = {
  accommodation: "Accommodation",
  transport: "Transport",
  tours: "Tours",
  experiences: "Experiences",
  food: "Food and drink",
  other: "Other",
};

export type AdminBusiness = {
  id: string;
  display_name: string;
  legal_name: string | null;
  category: string;
  country: string;
  city: string | null;
  contact_email: string;
  contact_phone: string | null;
  website: string | null;
  status: BusinessStatus;
  review_note: string | null;
  reviewed_at: string | null;
  stellar_receiving_key: string | null;
  receiving_key_source: "provided" | "kwanpay" | "owner" | null;
  created_at: string;
  paid_requests: number;
};

export const businessReviewSchema = z
  .object({
    decision: z.enum(["approve", "reject", "suspend"]),
    note: z.string().trim().max(300).optional(),
  })
  .refine((v) => v.decision === "approve" || (v.note ?? "").length >= 5, {
    message: "Give the business a reason (at least 5 characters).",
    path: ["note"],
  });

/** Businesses for the review screen, newest first, with paid request counts. */
export async function loadBusinesses(supabase: SupabaseClient): Promise<AdminBusiness[]> {
  const { data, error } = await supabase
    .from("businesses")
    .select(
      "id, display_name, legal_name, category, country, city, contact_email, contact_phone, website, status, review_note, reviewed_at, stellar_receiving_key, receiving_key_source, created_at, payment_requests(status)"
    )
    .order("created_at", { ascending: false })
    .limit(200);
  if (error) throw error;

  return (data ?? []).map((row) => {
    const { payment_requests: requests, ...business } = row as typeof row & {
      payment_requests: { status: string }[] | null;
    };
    return {
      ...(business as Omit<AdminBusiness, "paid_requests">),
      paid_requests: (requests ?? []).filter((r) => r.status === "paid").length,
    };
  });
}
