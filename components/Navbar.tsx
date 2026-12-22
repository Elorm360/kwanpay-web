"use client";

import { useEffect, useState } from "react";
import Link from "@/components/ui/SiteLink";
import { usePathname } from "next/navigation";
import { ArrowRight, Menu, X } from "lucide-react";

import { Logo } from "@/components/Logo";
import { ButtonLink } from "@/components/ui/Button";
import { BUSINESS_PORTAL_PATH } from "@/lib/paths";

// Absolute "/#..." hrefs so the links also work from other pages.
const navLinks = [
  { href: "/#how-it-works", label: "How it works" },
  { href: "/travelers", label: "Travelers" },
  { href: "/business", label: "Businesses" },
  { href: "/contact", label: "Contact" },
];

/** The main action for whoever is reading: businesses on business pages, travelers elsewhere. */
function mainAction(pathname: string) {
  return pathname.startsWith("/business")
    ? { href: BUSINESS_PORTAL_PATH, label: "Accept payments" }
    : { href: "/travelers#app", label: "Get the app" };
}
// Roadmap and FAQ live in the footer.

/** Dark bar on every page, matching the dark home hero. */
export default function Navbar() {
  const pathname = usePathname();
  const [scrolled, setScrolled] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 8);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  useEffect(() => {
    if (!menuOpen) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") setMenuOpen(false);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [menuOpen]);

  const isCurrent = (href: string) => !href.includes("#") && pathname === href;
  const solid = scrolled || menuOpen || pathname !== "/";
  const action = mainAction(pathname);

  return (
    <header
      className={`fixed inset-x-0 top-0 z-50 border-b transition-colors duration-200 print:hidden ${
        solid ? "border-white/10 bg-ink-deep/95 backdrop-blur-md" : "border-transparent bg-transparent"
      }`}
    >
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between gap-6 px-6 md:h-[72px]">
        <Link href="/" aria-label="KwanPay home" onClick={() => setMenuOpen(false)}>
          <Logo size={34} onDark />
        </Link>

        <nav aria-label="Main" className="hidden items-center gap-7 lg:flex">
          {navLinks.map((link) => (
            <Link
              key={link.href}
              href={link.href}
              aria-current={isCurrent(link.href) ? "page" : undefined}
              className="text-[15px] font-medium text-white/70 transition-colors hover:text-white aria-[current=page]:text-white aria-[current=page]:underline aria-[current=page]:decoration-amber aria-[current=page]:decoration-2 aria-[current=page]:underline-offset-8"
            >
              {link.label}
            </Link>
          ))}
        </nav>

        <div className="flex items-center gap-2">
          <Link
            href={BUSINESS_PORTAL_PATH}
            aria-current={isCurrent(BUSINESS_PORTAL_PATH) ? "page" : undefined}
            className="hidden px-3 py-3 text-[15px] font-medium text-white/80 hover:text-white md:block"
          >
            Business sign in
          </Link>
          <span className="hidden sm:block">
            <ButtonLink href={action.href} variant="accent" className="!px-5 !py-2.5">
              {action.label}
            </ButtonLink>
          </span>
          <button
            type="button"
            onClick={() => setMenuOpen((open) => !open)}
            aria-label={menuOpen ? "Close menu" : "Open menu"}
            aria-expanded={menuOpen}
            aria-controls="mobile-menu"
            className="flex h-11 w-11 items-center justify-center rounded-full text-white hover:bg-white/10 lg:hidden"
          >
            {menuOpen ? <X size={22} /> : <Menu size={22} />}
          </button>
        </div>
      </div>

      {menuOpen && (
        <nav id="mobile-menu" aria-label="Main" className="border-t border-white/10 bg-ink-deep px-6 pb-6 pt-2 lg:hidden">
          <ul className="mx-auto max-w-6xl">
            {navLinks.map((link) => (
              <li key={link.href}>
                <Link
                  href={link.href}
                  onClick={() => setMenuOpen(false)}
                  aria-current={isCurrent(link.href) ? "page" : undefined}
                  className="block border-b border-white/10 py-4 text-lg font-semibold text-white"
                >
                  {link.label}
                </Link>
              </li>
            ))}
          </ul>
          <div className="mt-6 flex flex-col gap-3">
            <ButtonLink href={BUSINESS_PORTAL_PATH} variant="onDark" className="w-full md:hidden">
              Business sign in
            </ButtonLink>
            <ButtonLink href={action.href} variant="accent" className="w-full sm:hidden">
              {action.label}
              <ArrowRight size={16} aria-hidden />
            </ButtonLink>
          </div>
        </nav>
      )}
    </header>
  );
}
