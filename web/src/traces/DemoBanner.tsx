import { Link } from "react-router-dom";

export function DemoBanner() {
  return (
    <div
      data-testid="demo-banner"
      className="shrink-0 border-b border-line bg-accent-soft px-4 py-2 text-center text-meta text-ink"
    >
      Trail is a snails logs-and-traces demo, not an APM. A private query agent
      answers questions about the live logs.
      <Link
        to="/about"
        className="ml-1 text-accent underline-offset-2 hover:underline"
      >
        About this demo
      </Link>
    </div>
  );
}
