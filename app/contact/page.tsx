"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import {
  ArrowRight,
  BedDouble,
  Building2,
  Code2,
  Handshake,
  LifeBuoy,
  Mail,
  MapPin,
  MessageSquare,
  Plane,
  TrendingUp,
  User,
  type LucideIcon,
} from "lucide-react";

import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import { FormError, SubmitButton } from "@/components/forms/FunnelLayout";
import Honeypot from "@/components/forms/Honeypot";
import SuccessCard from "@/components/forms/SuccessCard";
import TextInput from "@/components/forms/TextInput";
import { submitDemo, type DemoRequestData } from "@/lib/demo";
import { BUSINESS_PORTAL_PATH } from "@/lib/paths";
import { CONTACT_EMAIL } from "@/lib/site";

type Role = DemoRequestData["user_type"];

/** Who is writing in. Values are the lead roles the admin CRM already uses. */
const topics: { key: string; role: Role; label: string; icon: LucideIcon; prompt: string; placeholder: string }[] = [
  {
    key: "traveler",
    role: "Traveler",
    label: "I'm a traveler",
    icon: Plane,
    prompt: "What would you like to know?",
    placeholder: "For example: when the app is coming, or how paying a business works.",
  },
  {
    key: "business",
    role: "Tourism Business",
    label: "I run a business",
    icon: BedDouble,
    prompt: "How can we help your business?",
    placeholder: "For example: how payouts work, or taking payments for group tours.",
  },
  {
    key: "partner",
    role: "Partner",
    label: "Partnership",
    icon: Handshake,
    prompt: "Tell us about the partnership",
    placeholder: "Who you are and what you have in mind.",
  },
  {
    key: "investor",
    role: "Investor",
    label: "Investing",
    icon: TrendingUp,
    prompt: "What would you like to talk about?",
    placeholder: "A little about you or your fund.",
  },
  {
    key: "developer",
    role: "Developer",
    label: "Something else",
    icon: Code2,
    prompt: "Your message",
    placeholder: "Developers, press or anything else: tell us what you need.",
  },
];

const empty = { full_name: "", email: "", country: "", company: "", message: "" };

export default function ContactPage() {
  const [topicKey, setTopicKey] = useState("traveler");
  const [form, setForm] = useState(empty);
  const [wantsCall, setWantsCall] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [submitted, setSubmitted] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [honeypot, setHoneypot] = useState("");

  // Links like /contact?topic=business open with that topic picked. The URL
  // is only known in the browser; started from a callback so state is set
  // after the first render.
  useEffect(() => {
    const wanted = new URLSearchParams(window.location.search).get("topic");
    if (wanted && topics.some((t) => t.key === wanted)) {
      Promise.resolve().then(() => setTopicKey(wanted));
    }
  }, []);

  const topic = topics.find((t) => t.key === topicKey) ?? topics[0];
  const isBusiness = topic.key === "business";
  const asksForCompany = isBusiness || topic.key === "partner" || topic.key === "investor";

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    setSubmitting(true);
    const message = form.message.trim();
    try {
      await submitDemo(
        {
          full_name: form.full_name,
          email: form.email,
          country: form.country,
          user_type: topic.role,
          company: asksForCompany ? form.company || null : null,
          // The lead record has no separate field for this, so it leads the message.
          message: isBusiness && wantsCall ? `[Would like a walkthrough call] ${message}`.trim() : message || null,
        },
        honeypot
      );
      setSubmitted(true);
    } catch (err) {
      setError(
        err instanceof Error && err.message
          ? err.message
          : "Something went wrong while sending your message. Please try again."
      );
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <>
      <Navbar />
      <main id="main" className="bg-paper px-6 pb-20 pt-28 md:pb-28 md:pt-36">
        <div className="mx-auto grid grid-cols-1 max-w-6xl gap-12 lg:grid-cols-[0.85fr_1.15fr] lg:gap-16">
          {/* Left: how to reach us */}
          <div className="lg:pt-4">
            <p className="text-sm font-semibold text-muted">Contact</p>
            <h1 className="mt-3 text-balance text-[2.4rem] font-extrabold leading-[1.06] tracking-tight text-ink md:text-5xl">
              How can we help?
            </h1>
            <p className="mt-5 max-w-lg text-lg leading-8 text-charcoal/80">
              Whether you&apos;re planning a trip or running a business that
              hosts travelers, a real person on our team reads every message.
            </p>

            <ul className="mt-10 space-y-3">
              <ContactWay
                icon={Mail}
                title="Email us"
                body={CONTACT_EMAIL}
                href={`mailto:${CONTACT_EMAIL}`}
              />
              <ContactWay
                icon={LifeBuoy}
                title="Need help with your account?"
                body="Email support"
                href={`mailto:${CONTACT_EMAIL}?subject=Support`}
              />
              <ContactWay
                icon={Building2}
                title="Ready to take payments?"
                body="Sign up your business"
                href={BUSINESS_PORTAL_PATH}
                internal
              />
            </ul>
          </div>

          {/* Right: the form */}
          <div className="rounded-sheet border border-line bg-white p-6 shadow-raised sm:p-8">
            {submitted ? (
              <SuccessCard
                title="Thanks, we've got your message."
                messageLines={
                  isBusiness
                    ? [
                        "We'll reply by email" + (wantsCall ? " to set up a time for a walkthrough." : "."),
                        "You can also sign up in the business portal right away.",
                      ]
                    : ["We'll reply by email.", "In the meantime, see what's coming on our roadmap."]
                }
                primaryLabel={isBusiness ? "Open the business portal" : "See the roadmap"}
                primaryHref={isBusiness ? BUSINESS_PORTAL_PATH : "/roadmap"}
              />
            ) : (
              <form onSubmit={handleSubmit} className="relative space-y-6">
                <Honeypot value={honeypot} onChange={setHoneypot} />

                <fieldset>
                  <legend className="text-sm font-bold text-ink">What&apos;s this about?</legend>
                  <div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-3">
                    {topics.map((t) => {
                      const Icon = t.icon;
                      const selected = t.key === topicKey;
                      return (
                        <label
                          key={t.key}
                          className={`flex cursor-pointer items-center gap-2 rounded-control border px-3 py-3 text-sm font-semibold transition-colors has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-amber/60 ${
                            selected
                              ? "border-ink bg-ink text-white"
                              : "border-line bg-white text-charcoal hover:border-ink/40"
                          }`}
                        >
                          <input
                            type="radio"
                            name="topic"
                            value={t.key}
                            checked={selected}
                            onChange={() => setTopicKey(t.key)}
                            className="sr-only"
                          />
                          <Icon size={16} className={selected ? "text-amber" : "text-muted"} aria-hidden />
                          {t.label}
                        </label>
                      );
                    })}
                  </div>
                </fieldset>

                <div className="grid grid-cols-1 gap-5 sm:grid-cols-2">
                  <TextInput
                    label="Your name"
                    icon={User}
                    name="full_name"
                    autoComplete="name"
                    minLength={2}
                    maxLength={100}
                    value={form.full_name}
                    onChange={(v) => setForm({ ...form, full_name: v })}
                    required
                  />
                  <TextInput
                    label="Email"
                    icon={Mail}
                    type="email"
                    name="email"
                    autoComplete="email"
                    maxLength={254}
                    value={form.email}
                    onChange={(v) => setForm({ ...form, email: v })}
                    required
                  />
                </div>

                <div className="grid grid-cols-1 gap-5 sm:grid-cols-2">
                  <TextInput
                    label="Country"
                    icon={MapPin}
                    name="country"
                    autoComplete="country-name"
                    minLength={2}
                    maxLength={100}
                    value={form.country}
                    onChange={(v) => setForm({ ...form, country: v })}
                    required
                    placeholder="Ghana"
                  />
                  {asksForCompany ? (
                    <TextInput
                      label={isBusiness ? "Business name" : "Organisation"}
                      icon={Building2}
                      name="company"
                      autoComplete="organization"
                      maxLength={150}
                      value={form.company}
                      onChange={(v) => setForm({ ...form, company: v })}
                      optional
                    />
                  ) : null}
                </div>

                <TextInput
                  label={topic.prompt}
                  icon={MessageSquare}
                  name="message"
                  maxLength={1900}
                  optional
                  textarea
                  rows={4}
                  value={form.message}
                  onChange={(v) => setForm({ ...form, message: v })}
                  placeholder={topic.placeholder}
                />

                {isBusiness ? (
                  <label className="flex cursor-pointer items-start gap-3 rounded-control bg-paper p-4 text-sm text-charcoal">
                    <input
                      type="checkbox"
                      checked={wantsCall}
                      onChange={(e) => setWantsCall(e.target.checked)}
                      className="mt-0.5 h-4 w-4 accent-[#1e2340]"
                    />
                    <span>
                      <span className="font-semibold text-ink">I&apos;d like a short walkthrough call</span>
                      <span className="block text-charcoal/70">We&apos;ll show you how taking payments works.</span>
                    </span>
                  </label>
                ) : null}

                <FormError message={error} />
                <SubmitButton submitting={submitting} label="Send message" submittingLabel="Sending…" />
                <p className="text-center text-xs leading-5 text-muted">
                  We&apos;ll only use your details to reply to you. See our{" "}
                  <Link href="/privacy" className="underline underline-offset-2">
                    privacy policy
                  </Link>
                  .
                </p>
              </form>
            )}
          </div>
        </div>
      </main>
      <Footer />
    </>
  );
}

function ContactWay({
  icon: Icon,
  title,
  body,
  href,
  internal = false,
}: {
  icon: LucideIcon;
  title: string;
  body: string;
  href: string;
  internal?: boolean;
}) {
  const inner = (
    <>
      <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-control bg-ink text-amber">
        <Icon size={18} aria-hidden />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block text-sm text-muted">{title}</span>
        <span className="block truncate font-semibold text-ink">{body}</span>
      </span>
      <ArrowRight size={16} className="shrink-0 text-muted transition-transform group-hover:translate-x-0.5" aria-hidden />
    </>
  );
  const className =
    "group flex items-center gap-4 rounded-card border border-line bg-white p-4 transition-shadow hover:shadow-card";
  return (
    <li>
      {internal ? (
        <Link href={href} className={className}>
          {inner}
        </Link>
      ) : (
        <a href={href} className={className}>
          {inner}
        </a>
      )}
    </li>
  );
}
