"use client";

import dynamic from "next/dynamic";

import { Loading } from "@/components/business/BusinessPortal";

/**
 * The portal runs only in the browser: it signs the owner in with a
 * session kept in this browser, and has nothing to pre-render or index.
 * Rendering it on the server would also need the Supabase settings at
 * build time.
 */
const BusinessPortal = dynamic(() => import("@/components/business/BusinessPortal"), {
  ssr: false,
  loading: () => <Loading label="Loading the business portal" />,
});

export default function BusinessPortalClient() {
  return <BusinessPortal />;
}
