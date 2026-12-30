// Reads the project's own request logs for signs of someone looking for a
// way in. The log service needs its own key: KWANPAY_LOGS_TOKEN, a Supabase
// access token limited to reading this project's logs (docs/ALERTS.md).

export type Finding = {
  kind: "probing" | "blocked_account" | "password_guessing";
  ip: string;
  place: string;
  count: number;
};

/// Looks back further than the ten minutes between checks, because logs can
/// arrive late. Seeing the same thing twice does not alert twice.
const LOOK_BACK_MINUTES = 25;

/// Different things one address was refused. On 30 December 2026 real people
/// reached 1 and someone probing reached 71.
const PROBING_DOORS = 5;
const WRONG_PASSWORDS = 10;

/// What the app and website use themselves. Being refused here happens to
/// real people (a wrong password, an old session), so it doesn't count.
const OUR_AUTH = ["token", "verify", "signup", "otp", "resend", "recover", "user", "logout"];
const OUR_TABLES = [
  "businesses", "fx_rates", "notifications", "payment_methods", "payment_requests", "profiles", "transactions",
  "unmatched_payments", "user_stellar_wallets", "wallet_balances", "wallet_tags", "wallets",
];
const OUR_FUNCTIONS = [
  "cancel_payment_request", "close_money_request", "create_payment_request", "find_tag", "get_my_kyc_status",
  "get_payment_request_for_payer", "list_kwanpay_businesses", "mark_notifications_read", "my_money_requests",
  "recent_people", "reconcile_wallet", "register_business", "register_device_token", "request_money", "set_my_tag",
  "submit_app_feedback", "submit_kyc_documents", "unregister_device_token",
];
const OURS = `^/(auth/v1/(${OUR_AUTH.join("|")})|rest/v1/(${OUR_TABLES.join("|")}|rpc/(${OUR_FUNCTIONS.join("|")})))$`;

export const PROBING_SQL = `
select log_attributes['request.headers.cf_connecting_ip'] as ip,
  any(log_attributes['request.cf.country']) as place,
  uniqExact(log_attributes['request.path']) as tries
from logs
where source = 'edge_logs'
  and toInt32OrZero(log_attributes['response.status_code']) in (400, 401, 403, 404)
  and match(log_attributes['request.path'], '${OURS}') = 0
group by ip
having tries >= ${PROBING_DOORS} and ip != ''
order by tries desc
limit 5`;

export const SIGN_IN_SQL = `
select extract(event_message, '"remote_addr":"([^"]+)"') as ip,
  extract(event_message, '"error_code":"([a-z_]+)"') as code,
  uniqExact(extract(event_message, '"request_id":"([^"]+)"')) as tries
from logs
where source = 'auth_logs'
  and match(event_message, '"error_code":"(user_banned|invalid_credentials)"')
group by ip, code
having ip != '' and (code = 'user_banned' or tries >= ${WRONG_PASSWORDS})
order by tries desc
limit 10`;

type Row = Record<string, unknown>;

async function ask(ref: string, token: string, sql: string): Promise<Row[]> {
  const end = new Date();
  const start = new Date(end.getTime() - LOOK_BACK_MINUTES * 60_000);
  const query = new URLSearchParams({
    sql,
    iso_timestamp_start: start.toISOString(),
    iso_timestamp_end: end.toISOString(),
  });
  const res = await fetch(`https://api.supabase.com/v1/projects/${ref}/analytics/endpoints/logs?${query}`, {
    headers: { Authorization: `Bearer ${token}` },
    signal: AbortSignal.timeout(20_000),
  });
  if (!res.ok) {
    await res.body?.cancel();
    throw new Error(`The log service answered with error ${res.status}.`);
  }
  // A query can fail with a 200, so no list means no answer.
  const body = await res.json() as { result?: unknown; error?: unknown };
  if (body.error || !Array.isArray(body.result)) throw new Error("The log service didn't answer the question.");
  return body.result as Row[];
}

export async function watchLogs(ref: string, token: string): Promise<Finding[]> {
  const [probing, signIns] = await Promise.all([ask(ref, token, PROBING_SQL), ask(ref, token, SIGN_IN_SQL)]);
  return [
    ...probing.map((r): Finding => ({
      kind: "probing", ip: String(r.ip), place: String(r.place ?? ""), count: Number(r.tries),
    })),
    ...signIns.map((r): Finding => ({
      kind: r.code === "user_banned" ? "blocked_account" : "password_guessing",
      ip: String(r.ip), place: "", count: Number(r.tries),
    })),
  ];
}
