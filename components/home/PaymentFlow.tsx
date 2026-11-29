import QRCode from "qrcode";

import ProductTour from "@/components/home/ProductTour";
import { Eyebrow, Heading, Lead, Section } from "@/components/ui/Section";
import { SITE_URL } from "@/lib/site";

export default async function PaymentFlow() {
  // A decorative code for the example screen; scanning it opens this site.
  const qr = await QRCode.toString(SITE_URL, {
    type: "svg",
    margin: 0,
    errorCorrectionLevel: "M",
    color: { dark: "#13162b", light: "#ffffff" },
  });

  return (
    <Section id="how-it-works" tone="paper">
      <Eyebrow>How it works</Eyebrow>
      <Heading>Three taps from scan to paid.</Heading>
      <Lead>
        No cash hand-offs, no card that might be declined, no &ldquo;did it go
        through?&rdquo;. You and the business see the same result at the same
        time.
      </Lead>
      <ProductTour qrSvg={qr} />
    </Section>
  );
}
