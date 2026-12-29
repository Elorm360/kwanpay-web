"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import QRCode from "qrcode";

import { adminPasswordProblem } from "@/lib/admin-password";

type Mode = "signin" | "choose" | "code" | "setup" | "recovery" | "saved" | "request" | "reset";
type Method = "app" | "email";

const inputClass =
  "w-full rounded-2xl border border-slate-300 px-5 py-4 outline-none focus:border-[#1E2340]";
const primaryClass =
  "w-full rounded-full bg-[#D98E3B] py-4 font-semibold text-[#1E2340] disabled:opacity-60";
const linkClass =
  "text-sm font-semibold text-[#1E2340] underline-offset-4 hover:underline";

async function post(url: string, body: unknown) {
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  return { ok: res.ok && data.success, data };
}

export default function AdminLogin() {
  const router = useRouter();

  const [mode, setMode] = useState<Mode>("signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [code, setCode] = useState("");
  const [via, setVia] = useState<Method>("app");
  const [recoveryCode, setRecoveryCode] = useState("");
  const [setup, setSetup] = useState<{ qr: string; secret: string } | null>(null);
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  function go(next: Mode) {
    setMode(next);
    setCode("");
    setRecoveryCode("");
    if (next === "signin") setPassword("");
    setError(null);
    setNotice(null);
  }

  async function run(task: () => Promise<void>) {
    setError(null);
    setLoading(true);
    try {
      await task();
    } catch {
      setError("Unable to reach the server. Please try again.");
    } finally {
      setLoading(false);
    }
  }

  function enter() {
    router.push("/admin");
    router.refresh();
  }

  /** Every step sends the password again, so the server keeps nothing. */
  function signIn(
    e: React.SyntheticEvent,
    extra: { method?: Method; code?: string; recoveryCode?: string } = {}
  ) {
    e.preventDefault();
    void run(async () => {
      const { ok, data } = await post("/api/admin/login", { email, password, ...extra });
      if (!ok) {
        setCode("");
        setError(data.error ?? "Unable to sign in.");
        return;
      }
      if (data.step === "choose") return go("choose");
      if (data.step === "code") {
        setVia(data.via);
        go("code");
        if (data.via === "email") setNotice(`We sent a code to ${email}. It can take a minute.`);
        return;
      }
      if (data.step === "setup") {
        setSetup({ qr: await QRCode.toDataURL(data.uri, { width: 200, margin: 1 }), secret: data.secret });
        go("setup");
        return;
      }
      if (!data.recoveryCode) return enter();
      go("saved");
      setPassword("");
      setSetup(null);
      setRecoveryCode(data.recoveryCode);
    });
  }

  function handleRequest(e: React.FormEvent) {
    e.preventDefault();
    void run(async () => {
      const { ok, data } = await post("/api/admin/password/request", { email });
      if (!ok) {
        setError(data.error ?? "Unable to send a code.");
        return;
      }
      setMode("reset");
      setNotice(data.message);
    });
  }

  function handleReset(e: React.FormEvent) {
    e.preventDefault();
    const problem = adminPasswordProblem(newPassword, email);
    if (problem) return setError(problem);
    if (newPassword !== confirmPassword) {
      return setError("The two passwords do not match.");
    }
    void run(async () => {
      const { ok, data } = await post("/api/admin/password/reset", {
        email,
        code,
        password: newPassword,
      });
      if (!ok) {
        setError(data.error ?? "Unable to change the password.");
        return;
      }
      setPassword("");
      setCode("");
      setNewPassword("");
      setConfirmPassword("");
      setMode("signin");
      setNotice("Password changed. Sign in with your new password.");
    });
  }

  const title = {
    signin: "KwanPay Admin",
    choose: "Add a second step",
    code: "Enter your code",
    setup: "Set up your app",
    recovery: "Can't get a code?",
    saved: "Save your recovery code",
    request: "Reset your password",
    reset: "Choose a new password",
  }[mode];

  const intro = {
    signin: "Sign in with your administrator account.",
    choose: "Signing in needs your password and a code. How do you want to get your codes?",
    code:
      via === "app"
        ? "Open your authenticator app and enter the code for KwanPay Admin."
        : "Enter the 6-digit code from the email.",
    setup: "The app shows a new code every 30 seconds, even with no internet.",
    recovery:
      "Enter your recovery code. It clears your old set-up, and you choose again next.",
    saved:
      "If you can't get your codes one day, this gets you back in. It works once and won't be shown again.",
    request:
      "Enter your administrator email and we will send you a code to set a new password.",
    reset: "Enter the code from the email and your new password.",
  }[mode];

  return (
    <main className="flex min-h-screen items-center justify-center bg-[#EDEFF0] px-6">
      <div className="w-full max-w-md rounded-3xl bg-white p-8 shadow-2xl sm:p-10">
        <h1 className="text-center text-4xl font-black text-[#1E2340]">
          {title}
        </h1>
        <p className="mt-3 text-center text-slate-500">{intro}</p>

        {notice && (
          <p
            role="status"
            className="mt-6 rounded-2xl bg-emerald-50 px-4 py-3 text-sm text-emerald-800"
          >
            {notice}
          </p>
        )}

        {mode === "signin" && (
          <form onSubmit={(e) => signIn(e)} className="mt-8 space-y-5">
            <input
              type="email"
              placeholder="Email address"
              aria-label="Administrator email"
              autoComplete="email"
              required
              className={inputClass}
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
            <input
              type="password"
              placeholder="Password"
              aria-label="Administrator password"
              autoComplete="current-password"
              required
              className={inputClass}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
            />
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
            <button disabled={loading} className={primaryClass}>
              {loading ? "Signing in…" : "Sign in"}
            </button>
            <p className="text-center">
              <button type="button" onClick={() => go("request")} className={linkClass}>
                Forgot password?
              </button>
            </p>
          </form>
        )}

        {mode === "choose" && (
          <div className="mt-8 space-y-4">
            {(
              [
                ["app", "Authenticator app", "Safest. A free app on your phone makes the codes."],
                ["email", "Code by email", `We email ${email} a code each time. Only as safe as that inbox.`],
              ] as const
            ).map(([method, label, detail]) => (
              <button
                key={method}
                type="button"
                disabled={loading}
                onClick={(e) => signIn(e, { method })}
                className="w-full rounded-2xl border border-slate-300 px-5 py-4 text-left hover:border-[#1E2340] disabled:opacity-60"
              >
                <span className="block font-bold text-[#1E2340]">{label}</span>
                <span className="mt-1 block text-sm leading-6 text-slate-600 [overflow-wrap:anywhere]">{detail}</span>
              </button>
            ))}
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
          </div>
        )}

        {mode === "code" && (
          <form onSubmit={(e) => signIn(e, { method: via, code })} className="mt-8 space-y-5">
            <input
              key={mode}
              inputMode="numeric"
              placeholder="6-digit code"
              aria-label="6-digit code"
              autoComplete="one-time-code"
              autoFocus
              required
              pattern="[0-9]{6}"
              maxLength={6}
              className={`${inputClass} text-center font-mono tracking-[0.3em]`}
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
            />
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
            <button disabled={loading} className={primaryClass}>
              {loading ? "Checking…" : "Sign in"}
            </button>
            <p className="flex flex-wrap justify-center gap-x-6 gap-y-2">
              {via === "email" ? (
                <button
                  type="button"
                  disabled={loading}
                  onClick={(e) => signIn(e, { method: "email" })}
                  className={linkClass}
                >
                  Send a new code
                </button>
              ) : null}
              <button type="button" onClick={() => go("recovery")} className={linkClass}>
                {via === "app" ? "Lost your phone?" : "Can't open your email?"}
              </button>
              <button type="button" onClick={() => go("signin")} className={linkClass}>
                Start again
              </button>
            </p>
          </form>
        )}

        {mode === "setup" && setup && (
          <form onSubmit={(e) => signIn(e, { method: "app", code })} className="mt-8 space-y-5">
            <ol className="list-decimal space-y-2 pl-5 text-sm leading-6 text-slate-600">
              <li>Install Google Authenticator or Microsoft Authenticator on your phone.</li>
              <li>In the app, add an account and scan this QR code.</li>
              <li>Enter the 6-digit code the app shows.</li>
            </ol>
            {/* eslint-disable-next-line @next/next/no-img-element -- made in the browser */}
            <img src={setup.qr} alt="QR code for your authenticator app" width={200} height={200} className="mx-auto" />
            <details className="text-sm text-slate-600">
              <summary className="cursor-pointer font-semibold text-[#1E2340]">Can&apos;t scan it?</summary>
              <p className="mt-2">Enter this key in the app instead:</p>
              <p className="mt-1 select-all break-all font-mono text-[#1E2340]">{setup.secret}</p>
            </details>
            <input
              key={mode}
              inputMode="numeric"
              placeholder="6-digit code"
              aria-label="6-digit code"
              autoComplete="one-time-code"
              autoFocus
              required
              pattern="[0-9]{6}"
              maxLength={6}
              className={`${inputClass} text-center font-mono tracking-[0.3em]`}
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
            />
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
            <button disabled={loading} className={primaryClass}>
              {loading ? "Checking…" : "Turn on and sign in"}
            </button>
            <p className="text-center">
              <button type="button" onClick={() => go("choose")} className={linkClass}>
                Choose another way
              </button>
            </p>
          </form>
        )}

        {mode === "recovery" && (
          <form onSubmit={(e) => signIn(e, { recoveryCode })} className="mt-8 space-y-5">
            <input
              placeholder="Recovery code"
              aria-label="Recovery code"
              autoComplete="off"
              autoCapitalize="characters"
              spellCheck={false}
              required
              maxLength={64}
              className={`${inputClass} text-center font-mono`}
              value={recoveryCode}
              onChange={(e) => setRecoveryCode(e.target.value)}
            />
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
            <button disabled={loading} className={primaryClass}>
              {loading ? "Checking…" : "Continue"}
            </button>
            <p className="text-center">
              <button type="button" onClick={() => go("code")} className={linkClass}>
                Back to the code
              </button>
            </p>
          </form>
        )}

        {mode === "saved" && (
          <div className="mt-8 space-y-5">
            <p className="select-all rounded-2xl bg-slate-100 px-4 py-5 text-center font-mono text-lg font-bold text-[#1E2340]">
              {recoveryCode}
            </p>
            <p className="text-sm leading-6 text-slate-600">
              Write it on paper or keep it in a password manager. Don&apos;t keep it only on the same phone.
            </p>
            <button type="button" onClick={enter} className={primaryClass}>
              I&apos;ve saved it
            </button>
          </div>
        )}

        {mode === "request" && (
          <form onSubmit={handleRequest} className="mt-8 space-y-5">
            <input
              type="email"
              placeholder="Email address"
              aria-label="Administrator email"
              autoComplete="email"
              required
              className={inputClass}
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
            <button disabled={loading} className={primaryClass}>
              {loading ? "Sending…" : "Send code"}
            </button>
            <p className="text-center">
              <button type="button" onClick={() => go("signin")} className={linkClass}>
                Back to sign in
              </button>
            </p>
          </form>
        )}

        {mode === "reset" && (
          <form onSubmit={handleReset} className="mt-8 space-y-5">
            <p className="text-center text-sm text-slate-600">
              Code sent to <span className="font-semibold">{email}</span>
            </p>
            <input
              inputMode="numeric"
              placeholder="Code from the email"
              aria-label="Reset code"
              autoComplete="one-time-code"
              required
              maxLength={10}
              className={`${inputClass} text-center font-mono tracking-[0.3em]`}
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
            />
            <input
              type="password"
              placeholder="New password"
              aria-label="New password"
              autoComplete="new-password"
              required
              className={inputClass}
              value={newPassword}
              onChange={(e) => setNewPassword(e.target.value)}
            />
            <input
              type="password"
              placeholder="New password again"
              aria-label="Confirm new password"
              autoComplete="new-password"
              required
              className={inputClass}
              value={confirmPassword}
              onChange={(e) => setConfirmPassword(e.target.value)}
            />
            <p className="text-xs text-slate-500">
              At least 12 characters, with a capital letter, a small letter, a number and a symbol.
            </p>
            {error && (
              <p role="alert" className="text-sm font-medium text-red-600">
                {error}
              </p>
            )}
            <button disabled={loading} className={primaryClass}>
              {loading ? "Saving…" : "Set new password"}
            </button>
            <p className="flex justify-center gap-6">
              <button type="button" onClick={() => go("request")} className={linkClass}>
                Send a new code
              </button>
              <button type="button" onClick={() => go("signin")} className={linkClass}>
                Back to sign in
              </button>
            </p>
          </form>
        )}
      </div>
    </main>
  );
}
