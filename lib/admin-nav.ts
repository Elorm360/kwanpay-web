import type { AdminRole } from "./admin-types";

export type NavCounts = { kyc: number; businesses: number; feedback: number; alerts: number };
export const NO_COUNTS: NavCounts = { kyc: 0, businesses: 0, feedback: 0, alerts: 0 };

export type NavIcon = "overview" | "wallets" | "kyc" | "businesses" | "leads" | "feedback" | "alerts" | "team";
type NavItem = { href: string; label: string; icon: NavIcon; role: AdminRole; count?: keyof NavCounts };

export const NAV: { title: string | null; items: NavItem[] }[] = [
  { title: null, items: [{ href: "/admin", label: "Overview", icon: "overview", role: "viewer" }] },
  {
    title: "Customers",
    items: [
      { href: "/admin/wallets", label: "Wallets", icon: "wallets", role: "operator" },
      { href: "/admin/kyc", label: "ID checks", icon: "kyc", role: "operator", count: "kyc" },
      { href: "/admin/businesses", label: "Businesses", icon: "businesses", role: "operator", count: "businesses" },
    ],
  },
  {
    title: "Growth",
    items: [
      { href: "/admin/leads", label: "Leads", icon: "leads", role: "viewer" },
      { href: "/admin/feedback", label: "Feedback", icon: "feedback", role: "operator", count: "feedback" },
    ],
  },
  {
    title: "System",
    items: [
      { href: "/admin/alerts", label: "Alerts", icon: "alerts", role: "operator", count: "alerts" },
      { href: "/admin/team", label: "Team", icon: "team", role: "owner" },
    ],
  },
];

/** A wallet's own page belongs to Wallets; only /admin itself is Overview. */
export function isCurrent(href: string, pathname: string): boolean {
  return href === "/admin" ? pathname === href : pathname === href || pathname.startsWith(`${href}/`);
}
