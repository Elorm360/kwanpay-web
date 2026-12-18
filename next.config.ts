import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  turbopack: {
    root: process.cwd(),
  },
  // Security headers on every page. The content policy is kept to rules
  // that can't break the site's own scripts: no framing by other sites
  // (clickjacking on the business portal and admin), no plugins, and forms
  // and <base> limited to this site.
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          {
            key: "Content-Security-Policy",
            value: "frame-ancestors 'none'; base-uri 'self'; object-src 'none'; form-action 'self'",
          },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
          { key: "Strict-Transport-Security", value: "max-age=63072000; includeSubDomains; preload" },
        ],
      },
    ];
  },
  // Old links: the waitlist became early access, and the demo form became the contact page.
  async redirects() {
    return [
      { source: "/waitlist", destination: "/early-access", permanent: false },
      { source: "/demo", destination: "/contact?topic=business", permanent: false },
    ];
  },
};

export default nextConfig;
