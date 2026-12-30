import { ChevronLeft } from "lucide-react";
import Link from "next/link";

import WalletHold from "@/components/admin/WalletHold";
import { Avatar, Badge } from "@/components/admin/ui";
import { TESTNET_EXPLORER } from "@/lib/supabase-browser";
import {
  adminDateTime,
  signedAmount,
  WALLET_HISTORY_LIMIT,
  walletMoney,
  type WalletDetail,
} from "@/lib/wallet-admin";

const card = "rounded-2xl border border-line bg-white p-6";
const cell = "py-3 pr-4 align-top";

const STATUS_STYLES: Record<string, string> = {
  Completed: "text-success",
  Pending: "text-amber-ink",
};

export default function WalletView({ wallet, canRelease }: { wallet: WalletDetail; canRelease: boolean }) {
  return (
    <>
      <Link href="/admin/wallets" className="inline-flex min-h-9 items-center gap-1 text-sm font-semibold text-muted hover:text-ink">
        <ChevronLeft aria-hidden className="size-4" />
        All wallets
      </Link>
      <div className="mb-6 mt-2 flex flex-wrap items-center gap-x-4 gap-y-2">
        <Avatar name={wallet.full_name} />
        <div className="min-w-0 flex-1 basis-56">
          <h1 className="text-2xl font-extrabold tracking-tight text-ink sm:text-3xl">{wallet.full_name || "No name yet"}</h1>
          <p className="break-all text-muted">{wallet.email ?? "No email"}</p>
        </div>
        {wallet.hold ? <Badge tone="bad">On hold</Badge> : null}
      </div>
      <div className="grid items-start gap-6 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <section className={card}>
          <h2 className="font-bold text-ink">About this wallet</h2>
          <dl className="mt-4 grid gap-5 sm:grid-cols-2">
            <Fact label="Wallet ID" value={<span className="font-mono">{wallet.wallet_id}</span>} />
            <Fact label="Joined" value={adminDateTime(wallet.created_at)} />
            <Fact label="Verification" value={wallet.tier} />
            <Fact
              label="Business"
              value={wallet.business ? `${wallet.business.display_name} (${wallet.business.status})` : "None"}
            />
            <Fact
              label="KwanPay balances"
              value={
                wallet.balances.length
                  ? wallet.balances.map((b) => (
                      <span key={b.currency} className="block text-lg font-bold tabular-nums">
                        {walletMoney(b.available, b.currency)}
                      </span>
                    ))
                  : "None"
              }
            />
            <Fact
              label="Digital dollar account"
              value={
                wallet.address ? (
                  <>
                    <span className="block text-lg font-bold tabular-nums">
                      {wallet.digitalDollars === null
                        ? "Couldn't be read just now"
                        : walletMoney(wallet.digitalDollars, "USDC")}
                    </span>
                    <a
                      href={`${TESTNET_EXPLORER}/account/${wallet.address}`}
                      target="_blank"
                      rel="noreferrer"
                      className="break-all font-mono text-xs underline"
                    >
                      {wallet.address}
                    </a>
                  </>
                ) : (
                  "Not opened yet"
                )
              }
            />
          </dl>
        </section>

        <div className="grid gap-6">
          <WalletHold wallet={wallet} canRelease={canRelease} />
          {wallet.events.length ? (
            <section className={card}>
              <h2 className="font-bold text-ink">What admins have done</h2>
              <ul className="mt-4 space-y-4 text-sm">
                {wallet.events.map((e) => (
                  <li key={e.id}>
                    <p className="font-semibold text-ink">
                      {e.action === "hold" ? "Put on hold" : "Released"} by {e.admin_name}
                    </p>
                    <p className="text-muted [overflow-wrap:anywhere]">{e.reason}</p>
                    <p className="text-muted">{adminDateTime(e.created_at)}</p>
                  </li>
                ))}
              </ul>
            </section>
          ) : null}
        </div>
      </div>

      <section className={`${card} mt-6`}>
        <h2 className="font-bold text-ink">Transactions</h2>
        <Note count={wallet.transactions.length} what="What the customer sees in Activity" />
        {wallet.transactions.length ? (
          <div className="mt-4 overflow-x-auto">
            <table className="w-full min-w-[760px] text-left text-sm">
              <Head columns={["When (GMT)", "What", "Reference", "Status", "Amount"]} />
              <tbody className="divide-y divide-line">
                {wallet.transactions.map((t) => (
                  <tr key={t.id}>
                    <td className={`${cell} whitespace-nowrap text-muted`}>{adminDateTime(t.created_at)}</td>
                    <td className={cell}>
                      <span className="font-semibold text-ink">{t.type}</span>
                      <span className="block text-muted [overflow-wrap:anywhere]">{t.description}</span>
                    </td>
                    <td className={`${cell} font-mono text-xs text-muted`}>
                      {t.reference}
                      {t.provider_reference ? (
                        <span className="block max-w-56 truncate text-muted" title={t.provider_reference}>
                          {t.provider_reference}
                        </span>
                      ) : null}
                    </td>
                    <td className={`${cell} font-semibold ${STATUS_STYLES[t.status] ?? "text-red-700"}`}>{t.status}</td>
                    <td className="whitespace-nowrap py-3 text-right align-top font-semibold tabular-nums text-ink">
                      {walletMoney(signedAmount(t), t.currency)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : null}
      </section>

      <section className={`${card} mt-6`}>
        <h2 className="font-bold text-ink">Ledger</h2>
        <Note
          count={wallet.entries.length}
          what="Every change to the balances above. Digital dollar payments are recorded on their own network, not here"
        />
        {wallet.entries.length ? (
          <div className="mt-4 overflow-x-auto">
            <table className="w-full min-w-[640px] text-left text-sm">
              <Head columns={["When (GMT)", "Why", "Reference", "Change"]} />
              <tbody className="divide-y divide-line">
                {wallet.entries.map((e) => (
                  <tr key={e.id}>
                    <td className={`${cell} whitespace-nowrap text-muted`}>{adminDateTime(e.created_at)}</td>
                    <td className={cell}>
                      <span className="block font-semibold text-ink first-letter:uppercase">
                        {e.kind.replaceAll("_", " ")}
                      </span>
                      <span className="text-muted">{e.memo}</span>
                    </td>
                    <td className={`${cell} font-mono text-xs text-muted`}>{e.reference}</td>
                    <td className="whitespace-nowrap py-3 text-right align-top font-semibold tabular-nums text-ink">
                      {walletMoney(e.amount, e.currency)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : null}
      </section>
    </>
  );
}

function Fact({ label, value }: { label: string; value: React.ReactNode }) {
  return (
    <div>
      <dt className="text-muted">{label}</dt>
      <dd className="mt-1 font-semibold text-ink">{value}</dd>
    </div>
  );
}

function Note({ count, what }: { count: number; what: string }) {
  return (
    <p className="mt-1 text-sm text-muted">
      {what}.{" "}
      {count === 0 ? "Nothing yet." : count === WALLET_HISTORY_LIMIT ? `Showing the latest ${count}.` : null}
    </p>
  );
}

function Head({ columns }: { columns: string[] }) {
  return (
    <thead className="border-b border-line text-muted">
      <tr>
        {columns.map((c, i) => (
          <th
            key={c}
            scope="col"
            className={`py-2 font-semibold ${i === columns.length - 1 ? "text-right" : "pr-4"}`}
          >
            {c}
          </th>
        ))}
      </tr>
    </thead>
  );
}
