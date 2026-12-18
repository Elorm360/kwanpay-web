"use client";

import { Analytics, type BeforeSendEvent } from "@vercel/analytics/next";
import { useEffect } from "react";

import { rememberAttribution } from "@/lib/attribution";

/** Admin pages are for the team: keep them out of the visitor counts. */
function skipAdmin(event: BeforeSendEvent) {
  return new URL(event.url).pathname.startsWith("/admin") ? null : event;
}

/**
 * Vercel Web Analytics (page views, no cookies, no advertising trackers),
 * plus remembering which tagged link a visitor arrived from, so an
 * early-access sign-up later in the visit is credited to that link.
 */
export default function SiteAnalytics() {
  useEffect(() => {
    rememberAttribution();
  }, []);

  return <Analytics beforeSend={skipAdmin} />;
}
