import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  turbopack: {
    root: process.cwd(),
  },
  // The early-access waitlist is closed; old links land on the businesses page.
  async redirects() {
    return [{ source: "/waitlist", destination: "/business", permanent: false }];
  },
};

export default nextConfig;
