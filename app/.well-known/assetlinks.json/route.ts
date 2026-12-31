export const dynamic = "force-static";

/**
 * Lets the KwanPay Android app open trip links itself. The fingerprint is of
 * the key our own builds are signed with; Google Play will need its own added.
 */
export function GET() {
  return Response.json([
    {
      relation: ["delegate_permission/common.handle_all_urls"],
      target: {
        namespace: "android_app",
        package_name: "app.kwanpay",
        sha256_cert_fingerprints: [
          "27:E8:5F:32:7E:85:F7:9D:8D:B2:FF:23:22:3F:40:E7:E9:B3:21:23:FD:DA:34:6B:25:BB:2E:92:9A:8A:55:00",
        ],
      },
    },
  ]);
}
