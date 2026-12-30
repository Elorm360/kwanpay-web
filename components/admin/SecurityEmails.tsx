"use client";

import { useState } from "react";

import { button } from "./ui";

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
    <section className="rounded-2xl border border-line bg-white p-6">
      <h2 className="font-bold text-ink">Break-in emails</h2>
      <p className="mt-2 text-sm leading-6 text-muted">
        To get an email when someone tries to break in, add this address to UptimeRobot as a keyword monitor. The
        keyword is <code className="font-semibold">&quot;quiet&quot;:true</code>. Keep the address private.
      </p>
      <button
        type="button"
        onClick={copy}
        className={`${button.secondary} mt-4`}
      >
        Copy the address
      </button>
      <p role="status" className="mt-3 text-sm font-semibold text-muted">{message}</p>
    </section>
  );
}
