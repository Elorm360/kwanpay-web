import { afterEach, describe, expect, it, vi } from "vitest";

import { PROBING_SQL, watchLogs } from "../supabase/functions/_shared/log-watch";

vi.mock("server-only", () => ({}));
const { isSecurityCheckKey, securityCheckPath } = await import("../lib/security-check");

afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe("the private address for break-in emails", () => {
  it("opens only with its own key", () => {
    vi.stubEnv("ADMIN_SESSION_SECRET", "a".repeat(40));
    const key = new URL(securityCheckPath()!, "https://example.test").searchParams.get("key");
    expect(isSecurityCheckKey(key)).toBe(true);
    for (const wrong of [null, "", "x", `${key}x`, "é".repeat(43)]) expect(isSecurityCheckKey(wrong)).toBe(false);
    vi.stubEnv("ADMIN_SESSION_SECRET", "b".repeat(40));
    expect(isSecurityCheckKey(key)).toBe(false);
  });
  it("stays shut when the secret is missing", () => {
    vi.stubEnv("ADMIN_SESSION_SECRET", "");
    expect(securityCheckPath()).toBeNull();
    expect(isSecurityCheckKey("")).toBe(false);
  });
});

describe("watchLogs", () => {
  const answer = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

  it("turns log rows into findings", async () => {
    vi.stubGlobal("fetch", async (url: string) =>
      answer({
        result: new URL(url).searchParams.get("sql") === PROBING_SQL
          ? [{ ip: "192.0.2.7", place: "US", tries: 71 }]
          : [{ ip: "192.0.2.7", code: "user_banned", tries: "2" }, { ip: "192.0.2.8", code: "invalid_credentials", tries: 12 }],
      }));
    expect(await watchLogs("ref", "token")).toEqual([
      { kind: "probing", ip: "192.0.2.7", place: "US", count: 71 },
      { kind: "blocked_account", ip: "192.0.2.7", place: "", count: 2 },
      { kind: "password_guessing", ip: "192.0.2.8", place: "", count: 12 },
    ]);
  });
  it("never takes a failed answer for a quiet one", async () => {
    vi.stubGlobal("fetch", async () => answer({}, 401));
    await expect(watchLogs("ref", "token")).rejects.toThrow("error 401");
    vi.stubGlobal("fetch", async () => answer({ error: "bad query" }));
    await expect(watchLogs("ref", "token")).rejects.toThrow("didn't answer");
  });
});
