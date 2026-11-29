"use client";

import { useState } from "react";
import { Building2, Globe, Loader2, Mail, MapPin, Phone, Store, Tag } from "lucide-react";

import FormCard from "@/components/forms/FormCard";
import SelectInput from "@/components/forms/SelectInput";
import TextInput from "@/components/forms/TextInput";
import { getBrowserSupabase, portalError } from "@/lib/supabase-browser";

const CATEGORIES = [
  ["Tours", "tours"],
  ["Accommodation", "accommodation"],
  ["Transport", "transport"],
  ["Experiences", "experiences"],
  ["Food and drink", "food"],
  ["Other", "other"],
] as const;

// Not limited to Ghana: the database stores any ISO country code.
const COUNTRIES = [
  ["Ghana", "GH"],
  ["Nigeria", "NG"],
  ["Kenya", "KE"],
  ["South Africa", "ZA"],
  ["Rwanda", "RW"],
  ["Tanzania", "TZ"],
  ["Uganda", "UG"],
  ["Senegal", "SN"],
  ["Côte d'Ivoire", "CI"],
  ["Morocco", "MA"],
  ["Egypt", "EG"],
] as const;

export default function RegisterBusinessForm({
  onRegistered,
  defaultEmail,
}: {
  onRegistered: () => void;
  defaultEmail: string;
}) {
  const supabase = getBrowserSupabase();
  const [name, setName] = useState("");
  const [legalName, setLegalName] = useState("");
  const [category, setCategory] = useState<string>(CATEGORIES[0][0]);
  const [country, setCountry] = useState<string>(COUNTRIES[0][0]);
  const [city, setCity] = useState("");
  const [email, setEmail] = useState(defaultEmail);
  const [phone, setPhone] = useState("");
  const [website, setWebsite] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    if (name.trim().length < 2) {
      setError("Enter your business name.");
      return;
    }
    setBusy(true);
    setError(null);
    const { error: rpcError } = await supabase.rpc("register_business", {
      p_display_name: name.trim(),
      p_category: CATEGORIES.find(([label]) => label === category)?.[1] ?? "other",
      p_country: COUNTRIES.find(([label]) => label === country)?.[1] ?? "GH",
      p_contact_email: email.trim(),
      p_legal_name: legalName.trim() || null,
      p_city: city.trim() || null,
      p_contact_phone: phone.trim() || null,
      p_website: website.trim() || null,
    });
    setBusy(false);
    if (rpcError) {
      setError(portalError(rpcError, "We couldn't register your business. Check the details and try again."));
      return;
    }
    onRegistered();
  }

  return (
    <FormCard>
      <h2 className="text-xl font-bold text-ink">Register your business</h2>
      <p className="mt-2 leading-7 text-charcoal/75">
        Tell us about your business. We check every business before it can take payments, and we
        set up your account to receive them once you&apos;re approved.
      </p>
      <form onSubmit={submit} className="mt-6 grid grid-cols-1 gap-5 sm:grid-cols-2">
        <p className="text-sm font-bold text-ink sm:col-span-2">About your business</p>
        <div className="sm:col-span-2">
          <TextInput label="Business name travelers see" icon={Store} value={name} onChange={setName} required maxLength={80} />
        </div>
        <TextInput label="Registered name" icon={Building2} value={legalName} onChange={setLegalName} optional maxLength={120} />
        <SelectInput label="Category" icon={Tag} options={CATEGORIES.map(([l]) => l)} value={category} onChange={setCategory} />
        <SelectInput label="Country" icon={Globe} options={COUNTRIES.map(([l]) => l)} value={country} onChange={setCountry} />
        <TextInput label="City" icon={MapPin} value={city} onChange={setCity} optional maxLength={80} />
        <p className="mt-2 border-t border-line pt-5 text-sm font-bold text-ink sm:col-span-2">How we reach you</p>
        <TextInput label="Contact email" icon={Mail} type="email" value={email} onChange={setEmail} required />
        <TextInput label="Phone" icon={Phone} type="tel" value={phone} onChange={setPhone} optional maxLength={30} />
        <div className="sm:col-span-2">
          <TextInput label="Website" icon={Globe} type="url" value={website} onChange={setWebsite} optional placeholder="https://" />
        </div>
        {error ? <p className="text-sm font-semibold text-red-700 sm:col-span-2">{error}</p> : null}
        <div className="sm:col-span-2">
          <button
            type="submit"
            disabled={busy}
            className="inline-flex items-center justify-center gap-2 rounded-full bg-ink px-6 py-3.5 text-[15px] font-semibold text-white transition-colors hover:bg-ink-deep disabled:opacity-60"
          >
            {busy ? <Loader2 size={16} className="animate-spin" aria-hidden /> : null}
            {busy ? "Sending…" : "Send for review"}
          </button>
        </div>
      </form>
    </FormCard>
  );
}
