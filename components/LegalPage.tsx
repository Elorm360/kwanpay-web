import Footer from "@/components/Footer";
import Navbar from "@/components/Navbar";

export type LegalSection = { heading: string; body: React.ReactNode };

const slug = (text: string) =>
  text
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/(^-|-$)/g, "");

/** Privacy policy, terms and other legal text, inside the site's frame. */
export default function LegalPage({
  title,
  updated,
  intro,
  sections,
}: {
  title: string;
  updated: string;
  intro: React.ReactNode;
  sections: LegalSection[];
}) {
  return (
    <>
      <Navbar />
      <main id="main" className="bg-paper px-6 pb-20 pt-28 md:pb-28 md:pt-36">
        <div className="mx-auto grid max-w-6xl grid-cols-1 gap-10 lg:grid-cols-[220px_1fr] lg:gap-14">
          {/* On this page: sticky on wide screens */}
          <nav aria-label="On this page" className="hidden lg:block">
            <div className="sticky top-28">
              <p className="text-sm font-bold text-ink">On this page</p>
              <ul className="mt-3 space-y-1 border-l border-line">
                {sections.map((section) => (
                  <li key={section.heading}>
                    <a
                      href={`#${slug(section.heading)}`}
                      className="-ml-px block border-l border-transparent py-1.5 pl-4 text-sm text-muted hover:border-ink hover:text-ink"
                    >
                      {section.heading}
                    </a>
                  </li>
                ))}
              </ul>
            </div>
          </nav>

          <div className="min-w-0">
            <p className="text-sm font-semibold text-muted">Legal</p>
            <h1 className="mt-3 text-4xl font-extrabold tracking-tight text-ink md:text-5xl">{title}</h1>
            <p className="mt-3 text-sm font-medium text-muted">Last updated {updated}</p>

            <div className="mt-10 rounded-sheet border border-line bg-white p-6 shadow-card sm:p-8 md:p-12">
              <div className="leading-8 text-charcoal/80">{intro}</div>

              {sections.map((section) => (
                <section key={section.heading} id={slug(section.heading)} className="mt-10 scroll-mt-28">
                  <h2 className="text-xl font-bold text-ink">{section.heading}</h2>
                  <div className="mt-3 space-y-3 leading-8 text-charcoal/80 [&_a]:font-semibold [&_a]:text-amber-ink [&_a]:underline [&_ul]:list-disc [&_ul]:pl-6">
                    {section.body}
                  </div>
                </section>
              ))}
            </div>
          </div>
        </div>
      </main>
      <Footer />
    </>
  );
}
