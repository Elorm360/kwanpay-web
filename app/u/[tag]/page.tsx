import type { Metadata } from "next";
import { notFound } from "next/navigation";

import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import { ButtonLink } from "@/components/ui/Button";
import { parsePersonLink } from "@/lib/person-link";

export const metadata: Metadata = {
  title: "Pay someone on KwanPay",
  robots: { index: false, follow: false },
};

type Props = {
  params: Promise<{ tag: string }>;
  searchParams: Promise<{ amount?: string | string[] }>;
};

/**
 * What a normal phone camera opens when it scans someone's KwanPay code. It
 * never says whether the tag exists: that is only answered inside the app.
 */
export default async function PersonLinkPage({ params, searchParams }: Props) {
  const link = parsePersonLink((await params).tag, (await searchParams).amount);
  if (!link) notFound();

  return (
    <>
      <Navbar />
      <main id="main" className="bg-ink-deep px-6 pb-24 pt-36 text-white md:pt-44">
        <div className="mx-auto max-w-xl text-center">
          <h1 className="text-balance break-words text-4xl font-extrabold tracking-tight md:text-5xl">
            Pay @{link.tag} with KwanPay
          </h1>
          <p className="mt-6 text-lg leading-8 text-white/70">
            {link.amount ? `The amount on this code is ${link.amount} USDC. ` : ""}
            Open the KwanPay app, tap Send, then Scan a QR code. You&apos;ll see their name before
            you send anything.
          </p>
          <div className="mt-10 flex flex-wrap justify-center gap-3">
            <ButtonLink href="/early-access" variant="accent">
              Get early access
            </ButtonLink>
          </div>
        </div>
      </main>
      <Footer />
    </>
  );
}
