import LegalPage from "@/components/LegalPage";
import { pageMetadata } from "@/lib/page-metadata";
import { CONTACT_EMAIL } from "@/lib/site";

export const metadata = pageMetadata({
  title: "Report a Security Problem",
  description: "How to tell KwanPay about a security problem in the website or app.",
  path: "/security",
});

export default function SecurityPage() {
  return (
    <LegalPage
      title="Report a security problem"
      updated="December 30, 2026"
      intro={
        <p>
          Found something in KwanPay that could put people or their money at
          risk? Please tell us before you tell anyone else. Email{" "}
          <a className="font-semibold text-amber-ink underline" href={`mailto:${CONTACT_EMAIL}?subject=Security%20problem`}>{CONTACT_EMAIL}</a> with
          &ldquo;Security problem&rdquo; in the subject.
        </p>
      }
      sections={[
        {
          heading: "What to send",
          body: (
            <ul>
              <li>What you found, and where: the page, screen or address</li>
              <li>The steps to see it for ourselves</li>
              <li>What someone could do with it</li>
              <li>How we can reach you</li>
            </ul>
          ),
        },
        {
          heading: "Please don't",
          body: (
            <ul>
              <li>Open, change, copy or delete anyone else&apos;s information</li>
              <li>Slow down or interrupt KwanPay, or run automated scans against it</li>
              <li>Trick our team, users or partners into giving you access</li>
              <li>Share the problem publicly before we have fixed it</li>
            </ul>
          ),
        },
        {
          heading: "What we'll do",
          body: (
            <p>
              We&apos;ll read your report, tell you what we found, and let you
              know when it is fixed. KwanPay is small and in early access, so
              we can&apos;t offer payment for reports.
            </p>
          ),
        },
        {
          heading: "Problem with your own account?",
          body: (
            <p>
              If you think someone else has got into your account, reset your
              password in the app first, then email us from the address you
              signed up with.
            </p>
          ),
        },
      ]}
    />
  );
}
