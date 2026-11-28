// Minimal DFNS API client for Deno (Supabase Edge Functions).
//
// DFNS's TypeScript SDK targets Node.js, so this signs requests with Web
// Crypto instead. Every state-changing call needs a user-action signature:
//   1. POST /auth/action/init  -> challenge
//   2. sign clientData (JSON with the challenge) with the service account's
//      Ed25519 key
//   3. POST /auth/action       -> single-use user action token
//   4. send the real request with X-DFNS-USERACTION
// Docs: https://docs.dfns.co/guides/developers/signing-requests
//
// Secrets (Supabase Edge Function secrets, never in code):
//   DFNS_API_URL, DFNS_ORG_ID, DFNS_AUTH_TOKEN, DFNS_CRED_ID, DFNS_PRIVATE_KEY
//   DFNS_APP_ORIGIN (optional; derived from DFNS_API_URL when absent)

type Json = Record<string, unknown>;

export class DfnsError extends Error {
  constructor(message: string, readonly status?: number, readonly detail?: unknown) {
    super(message);
  }
}

function env(name: string): string {
  const value = Deno.env.get(name)?.trim();
  if (!value) throw new DfnsError(`Missing secret ${name}`);
  return value;
}

export function dfnsConfigured(): string[] {
  return ["DFNS_API_URL", "DFNS_ORG_ID", "DFNS_AUTH_TOKEN", "DFNS_CRED_ID", "DFNS_PRIVATE_KEY"]
    .filter((name) => !Deno.env.get(name)?.trim());
}

function baseUrl(): string {
  return env("DFNS_API_URL").replace(/\/+$/, "");
}

// The dashboard origin that goes into clientData. api.dfns.io -> app.dfns.io.
function appOrigin(): string {
  const explicit = Deno.env.get("DFNS_APP_ORIGIN")?.trim();
  if (explicit) return explicit.replace(/\/+$/, "");
  const host = new URL(baseUrl()).host.replace(/^api\./, "app.");
  return `https://${host}`;
}

function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// Accepts the PEM with real line breaks, with literal "\n", or on one line.
// Typed as ArrayBuffer-backed: Web Crypto's importKey rejects ArrayBufferLike.
function pemToDer(pem: string): Uint8Array<ArrayBuffer> {
  const body = pem
    .replace(/\\n/g, "\n")
    .replace(/-----BEGIN [A-Z ]+-----/, "")
    .replace(/-----END [A-Z ]+-----/, "")
    .replace(/\s+/g, "");
  const binary = atob(body);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

// Shape of the stored key, safe to show: the PEM label and decoded size.
// An Ed25519 private key (PKCS#8) is 48 bytes; a public key (SPKI) is 44.
export function privateKeyShape(): { label: string | null; bytes: number | null } {
  const pem = Deno.env.get("DFNS_PRIVATE_KEY") ?? "";
  const label = pem.match(/-----BEGIN ([A-Z ]+)-----/)?.[1] ?? null;
  try {
    return { label, bytes: pemToDer(pem).length };
  } catch {
    return { label, bytes: null };
  }
}

let cachedKey: CryptoKey | null = null;
async function signingKey(): Promise<CryptoKey> {
  if (cachedKey) return cachedKey;
  cachedKey = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(env("DFNS_PRIVATE_KEY")),
    { name: "Ed25519" },
    false,
    ["sign"],
  );
  return cachedKey;
}

function authHeaders(): Record<string, string> {
  return {
    "Authorization": `Bearer ${env("DFNS_AUTH_TOKEN")}`,
    "Content-Type": "application/json",
  };
}

// DFNS errors come as { message } or { error: { message, ... } }; keep the text.
function errorText(data: unknown, fallback: string): string {
  const pick = (value: unknown): string | null => {
    if (typeof value === "string" && value.trim()) return value;
    if (value && typeof value === "object") {
      const obj = value as Json;
      return pick(obj.message) ?? pick(obj.error) ?? pick(obj.reason) ?? null;
    }
    return null;
  };
  return (pick(data) ?? fallback).slice(0, 300);
}

async function call(method: string, path: string, body?: string, extra: Record<string, string> = {}) {
  const res = await fetch(`${baseUrl()}${path}`, {
    method,
    headers: { ...authHeaders(), ...extra },
    body,
  });
  const text = await res.text();
  let data: unknown = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  if (!res.ok) {
    throw new DfnsError(`DFNS ${method} ${path} failed: ${errorText(data, res.statusText)}`, res.status, data);
  }
  return data as Json;
}

// The docs show two shapes for the signed clientData; try the guide's first.
const CLIENT_DATA_FORMATS = ["webauthn-style", "sorted-minimal"] as const;
export type ClientDataFormat = typeof CLIENT_DATA_FORMATS[number];
let workingFormat: ClientDataFormat | null = null;

function clientDataFor(format: ClientDataFormat, challenge: string): string {
  return format === "webauthn-style"
    ? JSON.stringify({ type: "key.get", challenge, origin: appOrigin(), crossOrigin: false })
    : JSON.stringify({ challenge, type: "key.get" });
}

// Steps 1-3: returns a single-use user action token for this exact request.
export async function userActionToken(method: string, path: string, payload: string): Promise<{
  token: string;
  format: ClientDataFormat;
}> {
  const formats = workingFormat ? [workingFormat] : [...CLIENT_DATA_FORMATS];
  let lastError: unknown = null;

  for (const format of formats) {
    const init = await call("POST", "/auth/action/init", JSON.stringify({
      userActionPayload: payload,
      userActionHttpMethod: method,
      userActionHttpPath: path,
      userActionServerKind: "Api",
    }));
    const challenge = String(init.challenge ?? "");
    const challengeIdentifier = String(init.challengeIdentifier ?? "");
    const keys = ((init.allowCredentials as Json | undefined)?.key as Array<{ id: string }> | undefined) ?? [];
    const credId = keys.find((k) => k.id === env("DFNS_CRED_ID"))?.id ?? env("DFNS_CRED_ID");

    const clientData = new TextEncoder().encode(clientDataFor(format, challenge));
    const signature = new Uint8Array(
      await crypto.subtle.sign({ name: "Ed25519" }, await signingKey(), clientData),
    );

    try {
      const done = await call("POST", "/auth/action", JSON.stringify({
        challengeIdentifier,
        firstFactor: {
          kind: "Key",
          credentialAssertion: {
            credId,
            clientData: base64url(clientData),
            signature: base64url(signature),
          },
        },
      }));
      const token = String(done.userAction ?? "");
      if (!token) throw new DfnsError("DFNS returned no user action token", 500, done);
      workingFormat = format;
      return { token, format };
    } catch (error) {
      lastError = error;
    }
  }
  throw lastError instanceof Error ? lastError : new DfnsError("Signing failed");
}

export async function dfnsGet(path: string): Promise<Json> {
  return call("GET", path);
}

export async function dfnsPost(path: string, body: Json): Promise<Json> {
  const payload = JSON.stringify(body);
  const { token } = await userActionToken("POST", path, payload);
  return call("POST", path, payload, { "X-DFNS-USERACTION": token });
}

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

/// Has DFNS sign a Stellar transaction envelope (unsigned XDR, hex) with
/// the wallet's key, without broadcasting it. Waits briefly while DFNS
/// works through policies, and returns the finished signature request.
/// Docs: https://docs.dfns.co/api-reference/sign/stellar
export async function dfnsSignStellarTransaction(
  keyId: string,
  network: string,
  envelopeHex: string,
): Promise<Json> {
  let request = await dfnsPost(`/keys/${keyId}/signatures`, {
    network,
    kind: "Transaction",
    transaction: `0x${envelopeHex}`,
  });
  for (let i = 0; i < 15 && ["Pending", "Executing"].includes(String(request.status)); i++) {
    await sleep(1000);
    request = await dfnsGet(`/keys/${keyId}/signatures/${request.id}`);
  }
  if (!["Signed", "Confirmed"].includes(String(request.status))) {
    const reason = typeof request.reason === "string" ? `: ${request.reason}` : "";
    throw new DfnsError(`DFNS signature ${request.status ?? "failed"}${reason}`, 502);
  }
  return request;
}
