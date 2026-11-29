import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight, Compass } from "lucide-react";

import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import { ButtonLink } from "@/components/ui/Button";

export const metadata: Metadata = {
  title: "Page not found",
  robots: { index: false },
};

const elsewhere = [
  { href: "/travelers", label: "For travelers" },
  { href: "/business", label: "For businesses" },
  { href: "/roadmap", label: "Roadmap" },
  { href: "/contact", label: "Contact" },
];

export default function NotFound() {
  return (
    <>
      <Navbar />
      <main id="main" className="relative isolate overflow-hidden bg-ink-deep px-6 pb-24 pt-36 text-white md:pt-44">
        <div
          aria-hidden
          className="absolute inset-0 -z-10 bg-[linear-gradient(to_right,rgb(255_255_255/0.05)_1px,transparent_1px),linear-gradient(to_bottom,rgb(255_255_255/0.05)_1px,transparent_1px)] bg-[size:56px_56px] [mask-image:linear-gradient(to_bottom,black_40%,transparent)]"
        />
        <div className="mx-auto max-w-2xl text-center">
          <span className="mx-auto flex h-16 w-16 items-center justify-center rounded-card bg-white/10 text-amber">
            <Compass size={30} aria-hidden />
          </span>
          <p className="mt-8 font-mono text-sm font-semibold text-amber">404</p>
          <h1 className="mt-3 text-balance text-4xl font-extrabold tracking-tight md:text-6xl">
            This road doesn&apos;t lead anywhere.
          </h1>
          <p className="mt-6 text-lg leading-8 text-white/70">
            The page you&apos;re looking for has moved or never existed. Let&apos;s get your journey
            back on track.
          </p>
          <div className="mt-10 flex flex-wrap justify-center gap-3">
            <ButtonLink href="/" variant="accent">
              Back to home
              <ArrowRight size={16} aria-hidden />
            </ButtonLink>
            <ButtonLink href="/contact" variant="onDark">
              Contact us
            </ButtonLink>
          </div>
          <ul className="mt-12 flex flex-wrap justify-center gap-x-6 gap-y-3 text-sm">
            {elsewhere.map((link) => (
              <li key={link.href}>
                <Link
                  href={link.href}
                  className="inline-block py-2 font-semibold text-white/70 underline-offset-4 hover:text-white hover:underline"
                >
                  {link.label}
                </Link>
              </li>
            ))}
          </ul>
        </div>
      </main>
      <Footer />
    </>
  );
}
