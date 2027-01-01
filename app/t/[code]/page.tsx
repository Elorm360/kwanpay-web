import type { Metadata } from "next";
import { headers } from "next/headers";
import { notFound } from "next/navigation";
import { cache } from "react";

import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import { ButtonLink } from "@/components/ui/Button";
import { getClientIp } from "@/lib/client-ip";
import { hitRateLimit } from "@/lib/shared-rate-limit";
import { getSupabaseAdmin } from "@/lib/supabaseAdmin";
import { cedis, parseTripCode, tripDay, tripPayments, usdc, whyNotPayable, type PublicTrip } from "@/lib/trip";

type Props = { params: Promise<{ code: string }> };
type Found = { trip: PublicTrip; rate: number | null } | "busy" | null;

/** Read once for the page and its title. Limited per visitor, so codes can't be guessed. */
const findTrip = cache(async (value: string): Promise<Found> => {
  const code = parseTripCode(value);
  if (!code) return null;
  const { limited } = await hitRateLimit(`trip-page:${getClientIp(await headers())}`, 60, 600);
  if (limited) return "busy";
  const db = getSupabaseAdmin();
  const [trip, fx] = await Promise.all([
    db.rpc("public_trip", { p_code: code }),
    db.from("fx_rates").select("rate").eq("base_currency", "USD").eq("quote_currency", "GHS").maybeSingle(),
  ]);
  if (trip.error) {
    console.error("TRIP PAGE ERROR:", trip.error.code ?? trip.error.message);
    return "busy";
  }
  return trip.data ? { trip: trip.data as PublicTrip, rate: Number(fx.data?.rate) || null } : null;
});

/** What WhatsApp shows under the link. */
export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const found = await findTrip((await params).code);
  const robots = { index: false, follow: false };
  if (!found || found === "busy") return { title: "Your trip", robots };
  const title = `${found.trip.title} with ${found.trip.business_name}`;
  const description = "See what's included and pay with KwanPay.";
  return { title, description, robots, openGraph: { title, description } };
}

export default async function TripPage({ params }: Props) {
  const found = await findTrip((await params).code);
  if (!found) notFound();

  return (
    <>
      <Navbar />
      <main id="main" className="bg-ink-deep px-6 pb-24 pt-32 text-white md:pt-40">
        <div className="mx-auto max-w-xl">
          {found === "busy" ? (
            <h1 className="text-center text-3xl font-extrabold tracking-tight">
              We couldn&apos;t open this trip just now. Try again in a few minutes.
            </h1>
          ) : (
            <TripDetails {...found} />
          )}
        </div>
      </main>
      <Footer />
    </>
  );
}

function TripDetails({ trip, rate }: { trip: PublicTrip; rate: number | null }) {
  const problem = whyNotPayable(trip);
  const guide = cedis(trip.total, rate);
  const under = [trip.business_name, trip.business_city, trip.starts_on && tripDay(trip.starts_on)].filter(Boolean);
  return (
    <>
      <h1 className="text-balance break-words text-4xl font-extrabold tracking-tight md:text-5xl">{trip.title}</h1>
      <p className="mt-3 break-words text-white/70">{under.join(" · ")}</p>

      <div className="mt-8 rounded-3xl bg-white p-6 text-ink">
        <h2 className="text-sm font-semibold text-muted">What&apos;s included</h2>
        <ul className="mt-2 divide-y divide-line">
          {trip.items.map((item, i) => (
            <li key={i} className="flex justify-between gap-4 py-3">
              <span className="min-w-0 break-words">{item.title}</span>
              <span className="shrink-0 tabular-nums">{usdc(item.amount)}</span>
            </li>
          ))}
        </ul>
        <div className="flex justify-between gap-4 border-t border-line pt-4 font-bold">
          <span>Total</span>
          <span className="text-right tabular-nums">
            {usdc(trip.total)}
            {guide && <span className="block text-sm font-normal text-muted">{guide}</span>}
          </span>
        </div>
        {trip.note && <p className="mt-5 whitespace-pre-line break-words rounded-2xl bg-paper p-4">{trip.note}</p>}
      </div>

      <dl className="mt-4 divide-y divide-line rounded-3xl bg-white px-6 py-2 text-ink">
        {tripPayments(trip).map((payment) => (
          <div key={payment.label} className="flex justify-between gap-4 py-4">
            <dt>
              <span className="font-semibold">{payment.label}</span>
              <span className="block text-sm text-muted">{payment.state}</span>
            </dt>
            <dd className="shrink-0 font-semibold tabular-nums">{usdc(payment.amount)}</dd>
          </div>
        ))}
      </dl>

      {problem ? (
        <p className="mt-8 text-center text-lg">{problem}</p>
      ) : (
        <div className="mt-8 text-center">
          <ButtonLink href={`https://app.kwanpay.app/?trip=${trip.code}`} variant="accent" className="w-full">
            Pay {trip.due_part === "full" ? "" : `${trip.due_part} `}with KwanPay
          </ButtonLink>
          <p className="mt-4 text-sm leading-6 text-white/70">
            You&apos;ll sign in or create a free account first. KwanPay is in early access and uses test
            money for now, so no real money moves.
          </p>
        </div>
      )}
    </>
  );
}
