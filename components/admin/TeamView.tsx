"use client";

import { useState } from "react";

import { ADMIN_ROLES, type AdminRole, type AdminUser } from "@/lib/admin-types";
import { adminDateTime } from "@/lib/wallet-admin";
import TeamMemberPanel from "./TeamMemberPanel";
import { Avatar, Badge, button, Card, CardTitle, ErrorNote, field } from "./ui";

export const ROLE_HELP: Record<AdminRole, string> = {
  viewer: "Sees the numbers and leads. Can't change anything.",
  operator: "Reviews IDs, businesses, wallets and feedback.",
  admin: "Also releases held wallets and chooses who gets alerts.",
  owner: "Can do everything, and manages this team.",
};

export default function TeamView({ currentAdmin, initialUsers }: { currentAdmin: AdminUser; initialUsers: AdminUser[] }) {
  const [users, setUsers] = useState(initialUsers);
  const [email, setEmail] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [password, setPassword] = useState("");
  const [role, setRole] = useState<AdminRole>("operator");
  const [error, setError] = useState<string | null>(null);
  const [added, setAdded] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const selected = users.find((user) => user.id === selectedId) ?? null;

  async function createUser(event: React.FormEvent) {
    event.preventDefault();
    setSaving(true);
    setError(null);
    setAdded(null);
    try {
      const response = await fetch("/api/admin/users", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email, display_name: displayName, password, role }),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.error ?? "They couldn't be added. Try again.");
      setUsers((all) => [...all, data.user]);
      setAdded(data.user.display_name);
      setEmail("");
      setDisplayName("");
      setPassword("");
      setRole("operator");
    } catch (e) {
      setError(e instanceof Error ? e.message : "They couldn't be added. Try again.");
    } finally {
      setSaving(false);
    }
  }

  /** Returns what went wrong, or null once saved. */
  async function save(id: string, changes: Partial<AdminUser> | null): Promise<string | null> {
    try {
      const response = await fetch(`/api/admin/users/${id}`, {
        method: changes ? "PATCH" : "DELETE",
        ...(changes ? { headers: { "Content-Type": "application/json" }, body: JSON.stringify(changes) } : {}),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) return data.error ?? "That didn't save. Try again.";
      setUsers((all) => (changes ? all.map((user) => (user.id === id ? data.user : user)) : all.filter((user) => user.id !== id)));
      if (!changes) setSelectedId(null);
      return null;
    } catch {
      return "That didn't save. Check your connection and try again.";
    }
  }

  return (
    <div className="grid items-start gap-6 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
      <Card className="!pb-2">
        <CardTitle>{users.length === 1 ? "1 person" : `${users.length} people`}</CardTitle>
        <ul className="mt-3 divide-y divide-line">
          {users.map((user) => (
            <li key={user.id}>
              <button
                type="button"
                onClick={() => setSelectedId(user.id)}
                className="-mx-2 flex w-[calc(100%+1rem)] flex-wrap items-center gap-x-4 gap-y-2 rounded-xl px-2 py-3.5 text-left hover:bg-slate-50"
              >
                <Avatar name={user.display_name} />
                <span className="min-w-0 flex-1 basis-40">
                  <span className="block font-semibold text-ink">
                    {user.display_name}
                    {user.id === currentAdmin.id ? <span className="font-normal text-muted"> (you)</span> : null}
                  </span>
                  <span className="block break-all text-sm text-muted">{user.email}</span>
                </span>
                <span className="flex items-center gap-2">
                  {user.is_active ? null : <Badge tone="bad">No access</Badge>}
                  <Badge><span className="capitalize">{user.role}</span></Badge>
                </span>
                <span className="text-sm text-muted sm:w-44 sm:text-right">
                  {user.last_login_at ? `Last in ${adminDateTime(user.last_login_at)}` : "Never signed in"}
                </span>
              </button>
            </li>
          ))}
        </ul>
      </Card>

      <Card>
        <CardTitle>Add someone</CardTitle>
        <form onSubmit={createUser} className="mt-4 space-y-4">
          <label className="block text-sm font-semibold text-ink">
            Name
            <input
              value={displayName}
              onChange={(event) => setDisplayName(event.target.value)}
              required
              minLength={2}
              maxLength={100}
              autoComplete="off"
              className={`${field} mt-1.5 w-full font-normal`}
            />
          </label>
          <label className="block text-sm font-semibold text-ink">
            Email
            <input
              type="email"
              value={email}
              onChange={(event) => setEmail(event.target.value)}
              required
              autoComplete="off"
              className={`${field} mt-1.5 w-full font-normal`}
            />
          </label>
          <label className="block text-sm font-semibold text-ink">
            First password
            <input
              type="password"
              value={password}
              onChange={(event) => setPassword(event.target.value)}
              minLength={12}
              required
              autoComplete="new-password"
              aria-describedby="first-password-help"
              className={`${field} mt-1.5 w-full font-normal`}
            />
          </label>
          <p id="first-password-help" className="!mt-1.5 text-sm text-muted">
            At least 12 characters. Give it to them in person or by phone, not by email.
          </p>
          <RoleSelect value={role} onChange={setRole} />
          <ErrorNote>{error}</ErrorNote>
          {added ? (
            <p role="status" className="text-sm font-semibold text-success">
              {added} can sign in now. Ask them to do it soon, so two-step sign-in gets set up.
            </p>
          ) : null}
          <button disabled={saving} className={`${button.primary} w-full`}>
            {saving ? "Adding…" : "Add to the team"}
          </button>
        </form>
      </Card>

      {selected ? (
        <TeamMemberPanel
          key={selected.id}
          isYou={selected.id === currentAdmin.id}
          user={selected}
          onClose={() => setSelectedId(null)}
          onDelete={() => save(selected.id, null)}
          onUpdate={(changes) => save(selected.id, changes)}
        />
      ) : null}
    </div>
  );
}

export function RoleSelect({
  value,
  disabled,
  onChange,
}: {
  value: AdminRole;
  disabled?: boolean;
  onChange: (role: AdminRole) => void;
}) {
  return (
    <div>
      <label className="block text-sm font-semibold text-ink">
        Role
        <select
          value={value}
          disabled={disabled}
          onChange={(event) => onChange(event.target.value as AdminRole)}
          className={`${field} mt-1.5 w-full font-normal capitalize`}
        >
          {ADMIN_ROLES.map((role) => (
            <option key={role} value={role}>{role}</option>
          ))}
        </select>
      </label>
      <p className="mt-1.5 text-sm text-muted">{ROLE_HELP[value]}</p>
    </div>
  );
}
