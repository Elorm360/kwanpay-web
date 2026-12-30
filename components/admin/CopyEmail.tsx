"use client";

import { Check, Copy } from "lucide-react";
import { useState } from "react";

export default function CopyEmail({ email }: { email: string }) {
  const [state, setState] = useState<"idle" | "copied" | "failed">("idle");

  async function copy() {
    try {
      await navigator.clipboard.writeText(email);
      setState("copied");
      window.setTimeout(() => setState("idle"), 2000);
    } catch {
      setState("failed");
    }
  }

  const Icon = state === "copied" ? Check : Copy;
  return (
    <div className="mt-1 flex flex-wrap items-center gap-x-3">
      <a href={`mailto:${email}`} className="break-all text-muted underline-offset-4 hover:underline">
        {email}
      </a>
      <button type="button" onClick={copy} className="inline-flex min-h-9 items-center gap-1.5 text-sm font-semibold text-ink">
        <Icon aria-hidden className="size-4" />
        <span aria-live="polite">
          {state === "copied" ? "Copied" : state === "failed" ? "Couldn't copy" : "Copy"}
        </span>
      </button>
    </div>
  );
}
