/** A trip as public.public_trip() describes it to someone with its link. */
export type PublicTrip = {
  code: string;
  title: string;
  note: string | null;
  starts_on: string | null;
  items: { kind: string; title: string; amount: number }[];
  total: number;
  deposit: number;
  payments: { part: TripPart; amount: number; paid_at: string }[];
  due_part: TripPart | null;
  due_amount: number | null;
  cancelled: boolean;
  business_name: string;
  business_city: string | null;
  business_active: boolean;
};

type TripPart = "deposit" | "balance" | "full";

const LABELS: Record<TripPart, string> = { deposit: "Deposit", balance: "Balance", full: "Payment" };

/** The code in a trip link, tidied, or null. Same rule as the app's trip_link.dart. */
export function parseTripCode(value: string) {
  const code = value.toUpperCase();
  return /^[A-HJ-NP-Z2-9]{10}$/.test(code) ? code : null;
}

export const usdc = (amount: number) =>
  `${amount.toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 })} USDC`;

export const cedis = (amount: number, rate: number | null) =>
  rate && rate > 0 ? `≈ GH₵ ${Math.round(amount * rate).toLocaleString("en-US")}` : null;

export const tripDay = (day: string) =>
  new Date(`${day}T00:00:00Z`).toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" });

/** Each payment the trip takes, in order, and where it stands. */
export function tripPayments(trip: PublicTrip) {
  const parts: [TripPart, number][] =
    trip.deposit > 0
      ? [
          ["deposit", trip.deposit],
          ["balance", Math.round(trip.total * 100 - trip.deposit * 100) / 100],
        ]
      : [["full", trip.total]];
  return parts.map(([part, amount]) => ({
    label: LABELS[part],
    amount,
    state: trip.payments.some((p) => p.part === part)
      ? "Paid"
      : trip.cancelled
        ? "Not paid"
        : part === trip.due_part
          ? "Due now"
          : "After the deposit",
  }));
}

/** What the page says instead of a pay button, or null when it can be paid. */
export function whyNotPayable(trip: PublicTrip) {
  if (trip.cancelled) {
    return `${trip.business_name} cancelled this trip.${trip.payments.length ? " Ask them to return what was paid." : ""}`;
  }
  if (!trip.due_part) return "Paid in full. Enjoy your trip!";
  if (!trip.business_active) return "This business is not taking payments right now.";
  return null;
}
