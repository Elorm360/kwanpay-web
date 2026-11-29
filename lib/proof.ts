/**
 * Real, checkable facts the website shows. Every value here can be verified
 * on Stellar Testnet; update them only with new verified records.
 */
export const FIRST_MERCHANT_PAYMENT = {
  business: "Enono's Eatery",
  city: "Accra",
  amount: "5.00",
  asset: "USDC",
  date: "28 Nov 2026",
  txHash: "fdffd419ec8c52e849692019d81c5c149a7af18baf37b08f3aa596d8a74593de",
  ledger: 5976943,
  explorerUrl:
    "https://stellar.expert/explorer/testnet/tx/fdffd419ec8c52e849692019d81c5c149a7af18baf37b08f3aa596d8a74593de",
  /** The SEP-7 payment URI the business showed as a QR code (now paid). */
  sep7Uri:
    "web+stellar:pay?destination=GBINMOAXTZTREXCRIKKBHFW757Q5IDMEPDUDXK5BRECBJIHKFB2LB34B&amount=5.00&asset_code=USDC&asset_issuer=GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5&memo=%2F4JBBP4AlJ4NrLk4MmMgKZT70zftLQpE9kLCr6VrD%2BM%3D&memo_type=MEMO_HASH",
} as const;

export const BUSINESS_PORTAL_PATH = "/business/portal";
