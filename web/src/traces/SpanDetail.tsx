import type { ReactNode } from "react";
import { Link } from "react-router-dom";

import type { ScalarBag, SpanEvent, TraceSpan } from "../api/types";
import {
  formatAttributeValue,
  formatCount,
  formatDurationNanoseconds,
  formatOffsetNano,
  formatReceivedAt,
  formatUnixNanoTime,
} from "../api/format";
import { StatusBadge } from "../components/StatusBadge";
import { traceDetailPath } from "./routes";
import { attributeEntries, exceptionOf, sqlOf, type SpanException } from "./spans";

function Field({ label, value }: { label: string; value: string }) {
  return (
    <>
      <dt className="text-meta uppercase tracking-wide text-ink-muted">{label}</dt>
      <dd className="min-w-0 break-words text-ui text-ink">{value}</dd>
    </>
  );
}

function Section({
  title,
  count,
  children,
}: {
  title: string;
  count?: number;
  children: ReactNode;
}) {
  return (
    <section className="border-t border-line pt-3">
      <h3 className="text-meta uppercase tracking-wide text-ink-muted">
        {title}
        {count === undefined ? null : ` · ${count}`}
      </h3>
      <div className="mt-2">{children}</div>
    </section>
  );
}

function AttributeTable({ bag }: { bag: ScalarBag }) {
  const entries = attributeEntries(bag);
  if (entries.length === 0) {
    return <p className="text-ui text-ink-muted">None.</p>;
  }
  return (
    <table className="w-full table-fixed border-collapse text-ui">
      <tbody>
        {entries.map(([key, value]) => (
          <tr key={key} className="border-b border-line align-top last:border-b-0">
            <td className="w-[54%] break-words py-1 pr-2 text-meta text-ink-muted">{key}</td>
            <td className="break-words py-1 text-ink">{formatAttributeValue(value)}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

function eventOffset(event: SpanEvent, traceStartNano: bigint): string {
  return formatOffsetNano(BigInt(Math.trunc(event.timeUnixNano)) - traceStartNano);
}

function ExceptionCard({
  exception,
  event,
  traceStartNano,
}: {
  exception: SpanException;
  event: SpanEvent;
  traceStartNano: bigint;
}) {
  return (
    <div className="rounded-md border border-danger bg-danger-soft p-3">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <span className="text-ui font-medium text-danger">
          {exception.type ?? "Exception"}
        </span>
        <span className="text-meta text-ink-muted">
          {eventOffset(event, traceStartNano)} · {event.name}
        </span>
      </div>
      {exception.message === null ? null : (
        <p className="mt-2 whitespace-pre-wrap break-words text-ui text-ink">
          {exception.message}
        </p>
      )}
      {exception.stacktrace === null ? null : (
        <pre className="mt-2 max-h-80 overflow-auto whitespace-pre-wrap break-words rounded border border-line bg-surface-inset p-2 text-code text-ink-muted">
          {exception.stacktrace}
        </pre>
      )}
      {attributeEntries(event.attributes).length === 0 ? null : (
        <div className="mt-2">
          <AttributeTable bag={event.attributes} />
        </div>
      )}
    </div>
  );
}

function OtherEvent({
  event,
  traceStartNano,
}: {
  event: SpanEvent;
  traceStartNano: bigint;
}) {
  return (
    <div className="rounded-md border border-line bg-surface-inset p-2">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <span className="text-ui text-ink">{event.name}</span>
        <span className="text-meta text-ink-muted">
          {eventOffset(event, traceStartNano)}
        </span>
      </div>
      {attributeEntries(event.attributes).length === 0 ? null : (
        <div className="mt-1">
          <AttributeTable bag={event.attributes} />
        </div>
      )}
    </div>
  );
}

export function SpanDetail({
  span,
  traceStartNano,
}: {
  span: TraceSpan;
  traceStartNano: bigint;
}) {
  const sql = sqlOf(span);
  const exceptions = span.events.flatMap((event) => {
    const exception = exceptionOf(event);
    return exception === null ? [] : [{ event, exception }];
  });
  const exceptionEventIds = exceptions.map((item) => item.event);
  const otherEvents = span.events.filter((event) => !exceptionEventIds.includes(event));

  return (
    <aside
      data-testid="span-detail"
      className="self-start rounded-lg border border-line bg-surface lg:sticky lg:top-4"
    >
      <div className="border-b border-line p-3">
        <div className="flex flex-wrap items-center gap-2">
          <span className="text-meta uppercase tracking-wide text-ink-muted">Span</span>
          <span className="rounded-full border border-line-strong bg-surface-raised px-1.5 py-0.5 text-meta text-ink-muted">
            {span.kind}
          </span>
          <StatusBadge status={span.status} />
        </div>
        <h2 className="mt-2 break-words text-heading font-semibold text-ink">{span.name}</h2>
        {span.statusMessage === null ? null : (
          <p className="mt-1 break-words text-ui text-danger">{span.statusMessage}</p>
        )}
      </div>

      <div className="space-y-3 p-3">
        <dl className="grid grid-cols-[5.5rem_minmax(0,1fr)] gap-x-2 gap-y-1">
          <Field label="Duration" value={formatDurationNanoseconds(span.durationNano)} />
          <Field label="Start" value={formatUnixNanoTime(span.startUnixNano)} />
          <Field label="End" value={formatUnixNanoTime(span.endUnixNano)} />
          <Field label="Service" value={span.service} />
          <Field label="Host" value={span.host} />
          <Field label="Span id" value={span.spanId} />
          <Field label="Parent" value={span.parentSpanId ?? "root"} />
          <Field label="Received" value={formatReceivedAt(span.receivedAt)} />
          <Field label="Events" value={formatCount(span.events.length, "event", "events")} />
        </dl>

        <Section title="SQL">
          {sql === null ? (
            <p className="text-ui text-ink-muted">No SQL on this span.</p>
          ) : (
            <pre
              data-testid="span-sql"
              className="max-h-80 overflow-auto whitespace-pre-wrap break-words rounded border border-line bg-surface-inset p-2 text-code text-ink"
            >
              {sql}
            </pre>
          )}
        </Section>

        <Section title="Exceptions" count={exceptions.length}>
          {exceptions.length === 0 ? (
            <p className="text-ui text-ink-muted">None.</p>
          ) : (
            <div className="space-y-2">
              {exceptions.map(({ event, exception }) => (
                <ExceptionCard
                  key={`${event.timeUnixNano}-${event.name}`}
                  exception={exception}
                  event={event}
                  traceStartNano={traceStartNano}
                />
              ))}
            </div>
          )}
        </Section>

        <Section title="Events" count={otherEvents.length}>
          {otherEvents.length === 0 ? (
            <p className="text-ui text-ink-muted">None.</p>
          ) : (
            <div className="space-y-2">
              {otherEvents.map((event) => (
                <OtherEvent
                  key={`${event.timeUnixNano}-${event.name}`}
                  event={event}
                  traceStartNano={traceStartNano}
                />
              ))}
            </div>
          )}
        </Section>

        <Section title="Links" count={span.links.length}>
          {span.links.length === 0 ? (
            <p className="text-ui text-ink-muted">None.</p>
          ) : (
            <div data-testid="span-links" className="space-y-2">
              {span.links.map((link) => (
                <div
                  key={`${link.traceId}-${link.spanId}`}
                  className="rounded-md border border-line bg-surface-inset p-2"
                >
                  <div className="flex flex-wrap items-baseline justify-between gap-2">
                    <Link
                      to={traceDetailPath(link.traceId)}
                      className="break-all text-ui text-accent underline-offset-2 hover:underline"
                    >
                      {link.traceId}
                    </Link>
                    <span className="text-meta text-ink-muted">span {link.spanId}</span>
                  </div>
                  {attributeEntries(link.attributes).length === 0 ? null : (
                    <div className="mt-1">
                      <AttributeTable bag={link.attributes} />
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </Section>

        <Section title="Attributes" count={attributeEntries(span.attributes).length}>
          <AttributeTable bag={span.attributes} />
        </Section>

        <Section title="Resource" count={attributeEntries(span.resource).length}>
          <AttributeTable bag={span.resource} />
        </Section>
      </div>
    </aside>
  );
}
