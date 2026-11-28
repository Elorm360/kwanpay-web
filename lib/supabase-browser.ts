"use client";

import { createClient, type SupabaseClient } from "@supabase/supabase-js";

let client: SupabaseClient | null = null;

/**
 * Browser client for the business portal. Business owners sign in with
 * their KwanPay account; the session is kept in this browser only, and
 * row-level security limits them to their own business and requests.
 */
export function getBrowserSupabase(): SupabaseClient {
  if (client) return client;
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const anonKey = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !anonKey) throw new Error("Missing Supabase public environment variables");
  client = createClient(url, anonKey, {
    auth: { persistSession: true, autoRefreshToken: true, storageKey: "kwanpay-business-portal" },
  });
  return client;
}

/** Turns a Supabase or function error into a sentence for the business. */
export function portalError(error: unknown, fallback: string): string {
  if (error && typeof error === "object") {
    const e = error as { code?: string; message?: string; context?: unknown };
    // Messages raised by our own database checks are written for people.
    if (e.code === "P0001" && e.message) return e.message;
  }
  return fallback;
}

export const TESTNET_EXPLORER = "https://stellar.expert/explorer/testnet";
