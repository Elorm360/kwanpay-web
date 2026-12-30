import { Card, PageHeader } from "@/components/admin/ui";

/** Shown in place of a page this admin's role can't open. */
export default function OperatorOnly({
  title,
  needs = "Operator",
  children,
}: {
  title: string;
  needs?: "Operator" | "Owner";
  children: React.ReactNode;
}) {
  return (
    <>
      <PageHeader title={title} />
      <Card className="max-w-xl">
        <h2 className="text-lg font-bold text-ink">{needs} access needed</h2>
        <p className="mt-2 leading-7 text-muted">{children} Ask an owner to change your role.</p>
      </Card>
    </>
  );
}
