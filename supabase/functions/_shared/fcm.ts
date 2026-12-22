// Sends notifications to phones through Firebase Cloud Messaging (HTTP v1).
//
// Needs the secret FIREBASE_SERVICE_ACCOUNT: the JSON key of a Google
// service account allowed to send messages for the Firebase project.

import { Buffer } from "node:buffer";

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

export type PushMessage = { id: string; kind: string; title: string; body: string; reference: string };
export type PushResult = "sent" | "gone" | "failed";

/// The configured service account, or null when the secret is missing or
/// isn't a service account key. Never logs the value.
export function firebaseAccount(raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT")): ServiceAccount | null {
  if (!raw?.trim()) return null;
  try {
    const key = JSON.parse(raw);
    if (key.project_id && key.client_email && String(key.private_key).includes("PRIVATE KEY")) return key;
  } catch {
    // Reported below without the contents.
  }
  console.error("FIREBASE_SERVICE_ACCOUNT is set but is not a service account key");
  return null;
}

const base64url = (value: string | ArrayBuffer) =>
  Buffer.from(value as string).toString("base64url");

/// A short-lived Google access token for sending messages only.
export async function firebaseAccessToken(account: ServiceAccount): Promise<string> {
  const pem = account.private_key.replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    new Uint8Array(Buffer.from(pem, "base64")),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${
    base64url(JSON.stringify({
      iss: account.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }))
  }`;
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64url(signature)}`,
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) throw new Error(`Google refused the Firebase key (${res.status})`);
  return String(data.access_token);
}

/// The message as Firebase wants it. [phone] is a Firebase installation ID
/// (stored in device_tokens.token). PRIVATE lets the phone hide the amount
/// on the lock screen; the tag stops a retry from showing twice.
export function fcmPayload(phone: string, message: PushMessage) {
  return {
    message: {
      fid: phone,
      notification: { title: message.title, body: message.body },
      data: { kind: message.kind, reference: message.reference },
      android: {
        priority: "HIGH",
        ttl: "3600s",
        notification: { channel_id: "payments", visibility: "PRIVATE", tag: message.id },
      },
    },
  };
}

export async function sendPush(
  account: ServiceAccount,
  accessToken: string,
  phone: string,
  message: PushMessage,
): Promise<PushResult> {
  try {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify(fcmPayload(phone, message)),
    });
    if (res.ok) return "sent";
    const text = await res.text();
    // The app was removed or signed out, or the phone isn't one of ours.
    if (/"errorCode":\s*"(UNREGISTERED|SENDER_ID_MISMATCH)"/.test(text)) return "gone";
    console.error("Firebase refused a message:", res.status, /"status":\s*"(\w+)"/.exec(text)?.[1] ?? "");
    return "failed";
  } catch (error) {
    console.error("Firebase could not be reached:", error instanceof Error ? error.name : "error");
    return "failed";
  }
}
