import type { Metadata } from "next";

import { pageMetadata } from "@/lib/page-metadata";

export const metadata: Metadata = pageMetadata({
  title: "Join Early Access",
  description:
    "Join KwanPay early access and be among the first to pay for rides, stays, tours and meals in Ghana from one wallet on your phone.",
  path: "/early-access",
});

export default function EarlyAccessLayout({ children }: { children: React.ReactNode }) {
  return children;
}
