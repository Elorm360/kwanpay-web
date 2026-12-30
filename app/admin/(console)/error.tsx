"use client";

import { useEffect } from "react";

import { button, Card } from "@/components/admin/ui";

export default function AdminError({ error, retry }: { error: unknown; retry: () => void }) {
  useEffect(() => console.error("ADMIN PAGE ERROR:", error), [error]);
  return (
    <Card className="mx-auto mt-10 max-w-lg text-center">
      <h1 className="text-xl font-bold text-ink">This page couldn&apos;t load</h1>
      <p className="mt-2 text-muted">Nothing was changed. It is usually a short connection problem.</p>
      <button type="button" onClick={() => retry()} className={`${button.primary} mt-6`}>
        Try again
      </button>
    </Card>
  );
}
