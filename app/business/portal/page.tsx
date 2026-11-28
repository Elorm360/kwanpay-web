import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import BusinessPortal from "@/components/business/BusinessPortalClient";
import { pageMetadata } from "@/lib/page-metadata";

export const metadata = {
  ...pageMetadata({
    title: "Business portal",
    description: "Register your tourism business and ask travelers for USDC payments with a QR code.",
    path: "/business/portal",
  }),
  robots: { index: false, follow: false },
};

export default function BusinessPortalPage() {
  return (
    <>
      <Navbar />
      <main className="bg-paper px-4 pb-20 pt-28 sm:px-6 md:pt-32">
        <div className="mx-auto max-w-3xl">
          <BusinessPortal />
        </div>
      </main>
      <Footer />
    </>
  );
}
