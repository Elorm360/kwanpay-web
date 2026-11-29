const parts = [
  { name: "Stellar", role: "Settlement network" },
  { name: "USDC", role: "Digital dollars, issued by Circle" },
  { name: "DFNS", role: "Wallet keys, held off the phone" },
  { name: "SEP-7", role: "Standard payment QR codes" },
];

/** What KwanPay runs on, stated plainly. Text, not borrowed logos. */
export default function BuiltWith() {
  return (
    <section aria-label="What KwanPay is built with" className="border-y border-line bg-white px-6 py-8">
      <div className="kp-reveal mx-auto flex max-w-6xl flex-col gap-6 md:flex-row md:items-center md:justify-between">
        <p className="text-sm font-semibold text-muted">Built with</p>
        <ul className="grid grid-cols-2 gap-x-10 gap-y-5 md:flex md:gap-12">
          {parts.map((part) => (
            <li key={part.name}>
              <p className="text-lg font-extrabold tracking-tight text-ink">{part.name}</p>
              <p className="text-xs text-muted">{part.role}</p>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
