import type { Metadata } from "next";

import { pageMetadata } from "@/lib/page-metadata";

export const metadata: Metadata = pageMetadata({
  title: "Product Roadmap",
  description:
    "What you can use in KwanPay today, what we're building next, and the road to public launch in Ghana and across Africa.",
  path: "/roadmap",
});

export default function RoadmapLayout({ children }: { children: React.ReactNode }) {
  return children;
}
