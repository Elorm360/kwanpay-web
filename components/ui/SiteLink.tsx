"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import type { ComponentProps, MouseEvent } from "react";

import { samePageTarget } from "@/lib/same-page";

type Props = ComponentProps<typeof Link> & { href: string };

/**
 * next/link that also works for the page you are already on. Next.js does
 * nothing when a link points at the current address, so the logo on the
 * home page, "Businesses" on /business, or "How it works" when you've
 * scrolled away from it would appear dead. Those clicks scroll here instead:
 * to the top, or to the section.
 */
export default function SiteLink({ href, onClick, ...props }: Props) {
  const pathname = usePathname();

  function handleClick(event: MouseEvent<HTMLAnchorElement>) {
    onClick?.(event);
    if (event.defaultPrevented) return;
    // Let the browser handle new tabs and windows.
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;

    const target = samePageTarget(href, pathname);
    if (!target) return; // Another page: Next.js navigates and starts at the top.

    const behavior: ScrollBehavior = window.matchMedia("(prefers-reduced-motion: reduce)").matches
      ? "auto"
      : "smooth";

    if (target.hash) {
      const section = document.getElementById(target.hash);
      if (!section) return;
      event.preventDefault();
      section.scrollIntoView({ behavior, block: "start" });
      window.history.replaceState(window.history.state, "", `${pathname}#${target.hash}`);
      return;
    }

    event.preventDefault();
    window.scrollTo({ top: 0, behavior });
    if (window.location.hash) {
      window.history.replaceState(window.history.state, "", pathname);
    }
  }

  return <Link href={href} onClick={handleClick} {...props} />;
}
