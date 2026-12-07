-- The trace store for Trail and the telemetry traces prototype. A span
-- is identified by (trace_id, span_id), so an OTLP retry upserts rather than
-- duplicates. Timestamps are epoch nanoseconds kept as 64-bit integers; the
-- framework exporter emits microsecond-resolution values, external SDKs may
-- send finer ones. received_at is the storage time used by retention.
CREATE TABLE IF NOT EXISTS trace_spans (
  trace_id TEXT NOT NULL,
  span_id TEXT NOT NULL,
  parent_span_id TEXT,
  service TEXT NOT NULL,
  host TEXT NOT NULL,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  start_unix_nano INTEGER NOT NULL,
  end_unix_nano INTEGER,
  duration_nano INTEGER,
  status_code INTEGER NOT NULL DEFAULT 0,
  status_message TEXT,
  attributes TEXT NOT NULL DEFAULT '{}',
  events TEXT NOT NULL DEFAULT '[]',
  resource TEXT NOT NULL DEFAULT '{}',
  received_at TEXT NOT NULL,
  PRIMARY KEY (trace_id, span_id)
);

CREATE INDEX IF NOT EXISTS index_trace_spans_on_service_start ON trace_spans (service, start_unix_nano DESC);
CREATE INDEX IF NOT EXISTS index_trace_spans_on_root_start ON trace_spans (start_unix_nano DESC) WHERE parent_span_id IS NULL;
CREATE INDEX IF NOT EXISTS index_trace_spans_on_received_at ON trace_spans (received_at);
