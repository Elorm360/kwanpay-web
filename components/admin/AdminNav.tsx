"use client";

import {
  BadgeCheck,
  BellRing,
  LayoutDashboard,
  LogOut,
  Menu,
  MessageSquareText,
  Store,
  UserCog,
  UserPlus,
  Wallet,
  X,
  type LucideIcon,
} from "lucide-react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";

import { Logo } from "@/components/Logo";
import { isCurrent, NAV, type NavCounts, type NavIcon } from "@/lib/admin-nav";
import { hasAdminRole, type AdminRole } from "@/lib/admin-types";

const ICONS: Record<NavIcon, LucideIcon> = {
  overview: LayoutDashboard,
  wallets: Wallet,
  kyc: BadgeCheck,
  businesses: Store,
  leads: UserPlus,
  feedback: MessageSquareText,
  alerts: BellRing,
  team: UserCog,
};

const STALE_MS = 60_000;

/** Moving between pages keeps this menu, so its counts are asked for again. */
function useFreshCounts(pathname: string) {
  const router = useRouter();
  const last = useRef<number | null>(null);
  useEffect(() => {
    last.current ??= Date.now();
    const refresh = () => {
      if (document.visibilityState !== "visible" || Date.now() - (last.current ?? 0) < STALE_MS) return;
      last.current = Date.now();
      router.refresh();
    };
    refresh();
    document.addEventListener("visibilitychange", refresh);
    return () => document.removeEventListener("visibilitychange", refresh);
  }, [pathname, router]);
}

export default function AdminNav({ name, role, counts }: { name: string; role: AdminRole; counts: NavCounts }) {
  const pathname = usePathname();
  const menu = useRef<HTMLDialogElement>(null);
  const waiting = Object.values(counts).reduce((a, b) => a + b, 0);
  useFreshCounts(pathname);

  const body = (
    <NavBody name={name} role={role} counts={counts} pathname={pathname} onNavigate={() => menu.current?.close()} />
  );

  return (
    <>
      <div className="fixed inset-y-0 left-0 z-30 hidden w-64 flex-col bg-ink-deep lg:flex">
        <Link href="/admin" className="px-6 py-6">
          <Logo onDark size={32} />
        </Link>
        {body}
      </div>

      <div className="sticky top-0 z-30 flex items-center justify-between bg-ink-deep px-4 py-2.5 lg:hidden">
        <Link href="/admin">
          <Logo onDark size={30} />
        </Link>
        <button
          type="button"
          onClick={() => menu.current?.showModal()}
          className="flex min-h-11 items-center gap-2 rounded-xl px-3 text-sm font-semibold text-white"
        >
          {waiting ? <Count n={waiting} /> : null}
          <Menu aria-hidden className="size-5" />
          Menu
        </button>
      </div>
      <dialog
        ref={menu}
        aria-label="Admin menu"
        onClick={(event) => {
          if (event.target === menu.current) menu.current?.close();
        }}
        className="fixed inset-y-0 left-auto right-0 m-0 h-dvh max-h-none w-72 max-w-[85vw] bg-ink-deep backdrop:bg-ink-deep/60"
      >
        <div className="flex min-h-full flex-col">
          <button
            type="button"
            onClick={() => menu.current?.close()}
            aria-label="Close the menu"
            className="m-2 flex size-11 items-center justify-center self-end rounded-xl text-white"
          >
            <X aria-hidden className="size-5" />
          </button>
          {body}
        </div>
      </dialog>
    </>
  );
}

function Count({ n }: { n: number }) {
  return (
    <span className="rounded-full bg-amber px-2 py-0.5 text-xs font-bold tabular-nums text-ink-deep">
      {n > 99 ? "99+" : n}
      <span className="sr-only"> waiting</span>
    </span>
  );
}

function NavBody({
  name,
  role,
  counts,
  pathname,
  onNavigate,
}: {
  name: string;
  role: AdminRole;
  counts: NavCounts;
  pathname: string;
  onNavigate: () => void;
}) {
  return (
    <>
      <nav aria-label="Admin sections" className="flex-1 space-y-6 overflow-y-auto px-3 pb-6">
        {NAV.map((group) => {
          const items = group.items.filter((item) => hasAdminRole(role, item.role));
          if (!items.length) return null;
          return (
            <div key={group.title ?? "top"}>
              {group.title ? <p className="px-3 pb-1.5 text-xs font-semibold text-slate-400">{group.title}</p> : null}
              <ul className="space-y-0.5">
                {items.map((item) => {
                  const Icon = ICONS[item.icon];
                  const current = isCurrent(item.href, pathname);
                  const count = item.count ? counts[item.count] : 0;
                  return (
                    <li key={item.href}>
                      <Link
                        href={item.href}
                        onClick={onNavigate}
                        aria-current={current ? "page" : undefined}
                        className={`flex min-h-11 items-center gap-3 rounded-xl px-3 text-sm font-semibold transition-colors ${
                          current ? "bg-ink-soft text-white" : "text-slate-300 hover:bg-white/5 hover:text-white"
                        }`}
                      >
                        <Icon aria-hidden className={`size-5 shrink-0 ${current ? "text-amber" : ""}`} strokeWidth={1.75} />
                        <span className="flex-1">{item.label}</span>
                        {count ? <Count n={count} /> : null}
                      </Link>
                    </li>
                  );
                })}
              </ul>
            </div>
          );
        })}
      </nav>
      <div className="flex items-center gap-3 border-t border-white/10 px-5 py-4">
        <div className="min-w-0 flex-1">
          <p className="truncate text-sm font-semibold text-white">{name}</p>
          <p className="text-xs capitalize text-slate-400">{role}</p>
        </div>
        <SignOut />
      </div>
    </>
  );
}

function SignOut() {
  const router = useRouter();
  const [busy, setBusy] = useState(false);

  async function signOut() {
    setBusy(true);
    try {
      const response = await fetch("/api/admin/logout", { method: "POST" });
      if (!response.ok) throw new Error(`Sign out returned ${response.status}`);
      router.push("/admin/login");
      router.refresh();
    } catch (error) {
      console.error(error);
      setBusy(false);
      window.alert("You are still signed in. Check your connection and try again.");
    }
  }

  return (
    <button
      type="button"
      onClick={signOut}
      disabled={busy}
      className="flex min-h-11 items-center gap-2 rounded-xl px-3 text-sm font-semibold text-slate-300 hover:bg-white/5 hover:text-white disabled:opacity-50"
    >
      <LogOut aria-hidden className="size-4" />
      Sign out
    </button>
  );
}
