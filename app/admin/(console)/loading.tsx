export default function AdminLoading() {
  return (
    <div role="status" className="animate-pulse">
      <span className="sr-only">Loading</span>
      <div className="h-8 w-48 rounded-lg bg-slate-300/60" />
      <div className="mt-3 h-4 w-72 max-w-full rounded bg-slate-300/50" />
      <div className="mt-8 h-32 rounded-2xl bg-white" />
      <div className="mt-6 h-80 rounded-2xl bg-white" />
    </div>
  );
}
