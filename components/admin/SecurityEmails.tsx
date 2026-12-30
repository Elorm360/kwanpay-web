"use client";

import { useState } from "react";

/** The private address UptimeRobot asks, so break-in attempts are emailed. */
export default function SecurityEmails({ path }: { path: string }) {
  const [message, setMessage] = useState("");

  async function copy() {
    try {
      await navigator.clipboard.writeText(`${window.location.origin}${path}`);
      setMessage("Copied.");
    } catch {
      setMessage("Your browser didn't allow copying. Try another browser.");
    }
  }

  return (
    <section className="rounded-3xl border border-slate-200 bg-white p-6">
      <h2 className="font-bold text-[#1E2340]">Break-in emails</h2>
      <p className="mt-2 text-sm leading-6 text-slate-600">
        To get an email when someone tries to break in, add this address to UptimeRobot as a keyword monitor. The
        keyword is <code className="font-semibold">&quot;quiet&quot;:true</code>. Keep the address private.
      </p>
      <button
        type="button"
        onClick={copy}
        className="mt-4 rounded-xl border border-slate-300 px-5 py-2.5 text-sm font-semibold text-[#1E2340] hover:border-[#1E2340]"
      >
        Copy the address
      </button>
      <p role="status" className="mt-3 text-sm font-semibold text-slate-600">{message}</p>
    </section>
  );
}
