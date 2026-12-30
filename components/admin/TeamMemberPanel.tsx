"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";

import type { AdminRole, AdminUser } from "@/lib/admin-types";
import { adminDateTime } from "@/lib/wallet-admin";
import CopyEmail from "./CopyEmail";
import Drawer from "./Drawer";
import { RoleSelect } from "./TeamView";
import { button, ErrorNote, Fact, field } from "./ui";

const section = "mt-8 border-t border-line pt-6";

export default function TeamMemberPanel({
  isYou,
  user,
  onClose,
  onDelete,
  onUpdate,
}: {
  isYou: boolean;
  user: AdminUser;
  onClose: () => void;
  onDelete: () => Promise<string | null>;
  onUpdate: (changes: Partial<AdminUser>) => Promise<string | null>;
}) {
  const router = useRouter();
  const [role, setRole] = useState<AdminRole>(user.role);
  const [resetting, setResetting] = useState(false);
  const [resetDone, setResetDone] = useState(false);
  const [confirmation, setConfirmation] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function run(work: () => Promise<string | null>) {
    setBusy(true);
    setError(null);
    setError(await work());
    setBusy(false);
  }

  async function resetTwoStep(): Promise<string | null> {
    try {
      const response = await fetch(`/api/admin/users/${user.id}/two-step`, { method: "DELETE" });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) return data.error ?? "Unable to reset. Try again.";
    } catch {
      return "Unable to reset. Check your connection and try again.";
    }
    if (isYou) {
      router.push("/admin/login");
      router.refresh();
    } else {
      setResetting(false);
      setResetDone(true);
    }
    return null;
  }

  return (
    <Drawer title={user.display_name} subtitle={<CopyEmail email={user.email} />} onClose={onClose}>
      <dl className="mt-6 grid grid-cols-2 gap-4 rounded-xl bg-slate-50 p-5">
        <Fact label="Last signed in">{user.last_login_at ? adminDateTime(user.last_login_at) : "Never"}</Fact>
        <Fact label="Added">{adminDateTime(user.created_at)}</Fact>
      </dl>
      <ErrorNote className="mt-6">{error}</ErrorNote>

      <div className="mt-8">
        <RoleSelect value={role} disabled={busy || isYou} onChange={setRole} />
        {isYou ? (
          <p className="mt-2 text-sm text-muted">You can&apos;t change your own role or remove yourself.</p>
        ) : role !== user.role ? (
          <button type="button" disabled={busy} onClick={() => run(() => onUpdate({ role }))} className={`${button.primary} mt-4`}>
            {busy ? "Saving…" : "Save the role"}
          </button>
        ) : null}
      </div>

      {isYou ? null : (
        <div className={section}>
          <h3 className="font-bold text-ink">{user.is_active ? "They can sign in" : "They can't sign in"}</h3>
          <p className="mt-1 text-sm leading-6 text-muted">
            {user.is_active
              ? "Stop their access without deleting them. Their history stays, and you can turn it back on."
              : "Their history is kept. Turn access back on whenever you like."}
          </p>
          <button
            type="button"
            disabled={busy}
            onClick={() => run(() => onUpdate({ is_active: !user.is_active }))}
            className={`${button.secondary} mt-4`}
          >
            {user.is_active ? "Stop access" : "Give access back"}
          </button>
        </div>
      )}

      <div className={section}>
        <h3 className="font-bold text-ink">Two-step sign-in</h3>
        <p className="mt-1 text-sm leading-6 text-muted">
          {isYou
            ? "Changing phones, or want codes another way? Reset this, then sign in again and choose."
            : "If they can't get their codes, reset this. They are signed out, and set it up again next time."}
        </p>
        {resetDone ? (
          <p role="status" className="mt-4 text-sm font-semibold text-success">
            Reset. They set it up again when they next sign in.
          </p>
        ) : resetting ? (
          <div className="mt-4 flex flex-wrap gap-3">
            <button type="button" disabled={busy} onClick={() => run(resetTwoStep)} className={button.danger}>
              {isYou ? "Reset and sign me out" : "Reset and sign them out"}
            </button>
            <button type="button" disabled={busy} onClick={() => setResetting(false)} className={button.quiet}>
              Cancel
            </button>
          </div>
        ) : (
          <button type="button" disabled={busy} onClick={() => setResetting(true)} className={`${button.secondary} mt-4`}>
            Reset two-step sign-in
          </button>
        )}
      </div>

      {isYou ? null : (
        <div className="mt-8 rounded-xl border border-red-200 bg-red-50 p-5">
          <h3 className="font-bold text-red-800">Delete for good</h3>
          <label className="mt-1 block text-sm leading-6 text-red-800">
            This can&apos;t be undone. Type <strong className="break-all">{user.email}</strong> to confirm.
            <input
              type="email"
              value={confirmation}
              onChange={(event) => setConfirmation(event.target.value)}
              autoComplete="off"
              className={`${field} mt-3 w-full`}
            />
          </label>
          <button
            type="button"
            disabled={busy || confirmation !== user.email}
            onClick={() => run(onDelete)}
            className={`${button.danger} mt-3`}
          >
            Delete this admin
          </button>
        </div>
      )}
    </Drawer>
  );
}
