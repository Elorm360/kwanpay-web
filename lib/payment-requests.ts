/** Pure helpers for the business portal's payment requests (unit tested). */

export type RequestStatus = "open" | "paid" | "cancelled";
export type ShownStatus = RequestStatus | "expired";

export type RequestLike = {
  amount: number;
  status: RequestStatus;
  expires_at: string;
  paid_at: string | null;
};

/** What the business should see: an open request past its time is expired. */
export function shownStatus(r: Pick<RequestLike, "status" | "expires_at">, now = Date.now()): ShownStatus {
  if (r.status === "open" && new Date(r.expires_at).getTime() <= now) return "expired";
  return r.status;
}

/** Plain words for each status. */
export const STATUS_LABEL: Record<ShownStatus, string> = {
  open: "Waiting",
  paid: "Paid",
  cancelled: "Cancelled",
  expired: "Expired",
};

function sameLocalDay(a: Date, b: Date) {
  return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
}

/** Today's totals from the loaded requests, using the viewer's local day. */
export function summarizeToday(requests: RequestLike[], now = new Date()) {
  let received = 0;
  let paidCount = 0;
  let waiting = 0;
  for (const r of requests) {
    const status = shownStatus(r, now.getTime());
    if (status === "paid" && r.paid_at && sameLocalDay(new Date(r.paid_at), now)) {
      received += Number(r.amount);
      paidCount += 1;
    }
    if (status === "open") waiting += 1;
  }
  return { received: Math.round(received * 100) / 100, paidCount, waiting };
}

/** "USD 25.00": amounts are digital dollars, shown as dollars. */
export function formatUsd(amount: number) {
  return `USD ${Number(amount).toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}
