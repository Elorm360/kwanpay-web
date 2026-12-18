import { currentAttribution } from "@/lib/attribution";
import type { WaitlistRequestData } from "@/lib/waitlist-schema";

export async function submitWaitlist(data: WaitlistRequestData, honeypot = "") {
  const response = await fetch("/api/leads", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      source: "waitlist",
      full_name: data.full_name,
      email: data.email,
      country: data.country,
      audience_role: data.role,
      attribution: currentAttribution(),
      website: honeypot,
    }),
  });

  if (!response.ok) {
    const result = await response.json().catch(() => null);
    throw new Error(result?.error ?? "Unable to sign you up right now");
  }

  return true;
}
