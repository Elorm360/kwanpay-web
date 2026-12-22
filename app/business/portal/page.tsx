import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";
import BusinessPortal from "@/components/business/BusinessPortalClient";
import { pageMetadata } from "@/lib/page-metadata";

export const metadata = {
  ...pageMetadata({
    title: "Business portal",
    description: "Sign in to register your tourism business and take payments from travelers with a payment code.",
    path: "/business/portal",
  }),
  robots: { index: false, follow: false },
};

export default function BusinessPortalPage() {
  return (
    <>
      <Navbar />
      <main className="bg-paper px-4 pb-20 pt-28 sm:px-6 md:pt-32 print:bg-white print:p-0">
        <div className="mx-auto max-w-4xl">
          <BusinessPortal />
        </div>
      </main>
      <Footer />
    </>
  );
}
