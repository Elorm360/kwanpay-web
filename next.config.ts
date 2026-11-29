import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  turbopack: {
    root: process.cwd(),
  },
  // Old links: the waitlist is closed, and the demo form became the contact page.
  async redirects() {
    return [
      { source: "/waitlist", destination: "/business", permanent: false },
      { source: "/demo", destination: "/contact?topic=business", permanent: false },
    ];
  },
};

export default nextConfig;
