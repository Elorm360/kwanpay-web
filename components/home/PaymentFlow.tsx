import QRCode from "qrcode";

import ProductTour from "@/components/home/ProductTour";
import { Eyebrow, Heading, Lead, Section } from "@/components/ui/Section";
import { FIRST_MERCHANT_PAYMENT as PAID } from "@/lib/proof";

export default async function PaymentFlow() {
  const qr = await QRCode.toString(PAID.sep7Uri, {
    type: "svg",
    margin: 0,
    errorCorrectionLevel: "M",
    color: { dark: "#13162b", light: "#ffffff" },
  });

  return (
    <Section id="how-it-works" tone="paper">
      <Eyebrow>How it works</Eyebrow>
      <Heading>How a payment moves.</Heading>
      <Lead>
        No cash hand-offs, no card that might be declined, no &ldquo;did it go
        through?&rdquo;. Three steps, and both sides see the same record.
      </Lead>
      <ProductTour qrSvg={qr} />
    </Section>
  );
}
