# The web app

The Flutter app also runs in a browser, so people with an iPhone can test
KwanPay. Apple only allows wallet apps, including in TestFlight, from a
developer enrolled as an organization, so this comes first.

It is the same code as the Android app. `kwanpay_app/web/` holds the page it
starts from, its icons and our own copy of the QR reader.

## Differences from Android

- No pop-up alerts; messages are still under the bell.
- No fingerprint or face unlock.
- On a wide screen it stays phone-shaped.

## Hosting

A Vercel project of its own, separate from the website, because the website
turns the camera off and the wallet needs stricter rules:

- Root directory `kwanpay_app`, address `app.kwanpay.app`.
- Environment variables `SUPABASE_URL` and `SUPABASE_ANON_KEY`. Both are
  public values that the Android app also carries. No secret belongs here.
- `kwanpay_app/vercel.json` sets the build and the security headers. Only our
  own scripts run, and only Supabase, the payment network and Google's font
  files (for symbols Geist lacks) can be contacted. A new service must be
  added to `connect-src` or the browser blocks it.

To build it by hand: `bash tool/build_web.sh` in `kwanpay_app`.

## Guide for testers with an iPhone

1. Open the link in **Safari**.
2. Tap **Share**, then **Add to Home Screen**, then **Add**.
3. Open **KwanPay** from the Home Screen and create your account there. Safari
   and the Home Screen app don't share a sign-in.
4. Allow the camera when it asks, to scan QR codes.
5. It is test money only.
