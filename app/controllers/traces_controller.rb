# The trace API for the Trail UI. GET /traces lists stored traces,
# GET /traces/:id returns one trace, and POST /traces starts a trace
# workload. All three require the session JWT; the OTLP ingest endpoint has its
# own bearer token.
class TracesController < ApplicationController
  include SessionAuth

  before_action :authenticate_session!
  before_action :reject_cross_origin_write!, only: :create

  # GET /traces — the most recent root spans, one row per trace.
  # TraceSearchForm validates the query fields; TraceSearch turns the valid form
  # into the window and page boundary. The list returns one page plus the next
  # cursor and the service/operation choices.
  def index
    form = TraceSearchForm.new(params)
    unless form.valid?
      render(json: { error: form.errors.full_messages.join(", ") }, status: :bad_request)
      return
    end

    begin
      query = TraceSearch.from_form(form)
    rescue TraceSearch::Invalid => error
      render(json: { error: error.message }, status: :bad_request)
      return
    end

    rows = TraceSpan.trace_summaries(query)
    has_more = rows.length > query.limit
    rows = rows.first(query.limit) if has_more
    next_cursor = has_more ? query.next_cursor(rows.last) : nil
    facets = TraceSpan.trace_facets(query)
    render(json: {
      traces: rows.map { |row| summary_json(row) },
      next_cursor: next_cursor,
      facets: facets
    })
  end

  # GET /traces/:id — every span of one trace, ordered by start time.
  # The span tree is the UI's waterfall source. The root name decides whether
  # the trace belongs to internal work or the demo work.
  def show
    trace_id = params["id"]
    spans = TraceSpan.spans_for_trace(trace_id)
    if spans.empty?
      render(json: { error: "not_found" }, status: :not_found)
    else
      root = spans.find { |span| span.parent_span_id.nil? }
      render(json: {
        trace_id: trace_id,
        internal: root.nil? ? false : InternalOperations.internal_root?(root.name),
        spans: spans.map { |span| span_json(span) }
      })
    end
  end

  # POST /traces — start one trace workload. The app span wraps a parameterized
  # span-count read and the job enqueue, so the trace shows the framework's
  # request span, an app span, a database span with SQL text, and a job publish
  # span. The response is 202 because the job continues after the request.
  def create
    span_count = Snails.tracer.in_span(
      "trail.workload",
      attributes: { "trail.job" => "CountTraceSpansJob" }
    ) do |span|
      count = TraceSpan.count_stored_since(TraceSpan.retention_cutoff)
      span.set_attribute("trail.span_count", count)
      ActiveJob.enqueue(CountTraceSpansJob)
      count
    end
    render(json: { span_count: span_count, job: "queued" }, status: :accepted)
  end

  private

  # The list row keeps the root summary small; a nanos start stays a string
  # because an epoch nanosecond value does not fit a browser Number exactly.
  def summary_json(row)
    {
      trace_id: row["trace_id"],
      service: row["service"],
      name: row["name"],
      start_unix_nano: row["start_unix_nano"].to_s,
      duration_nano: row["duration_nano"],
      status: status_label(row["status_code"]),
      span_count: row["span_count"],
      error_count: row["error_count"],
      internal: InternalOperations.internal_root?(row["name"])
    }
  end

  # The detail span keeps the stored attributes, events, and resource bag for
  # the span inspector; ids and times stay strings for exactness. received_at
  # is stored as UTC text and formatted with the framework's ISO 8601 spelling.
  def span_json(span)
    {
      trace_id: span.trace_id,
      span_id: span.span_id,
      parent_span_id: span.parent_span_id,
      service: span.service,
      host: span.host,
      name: span.name,
      kind: span.kind,
      start_unix_nano: span.start_unix_nano.to_s,
      end_unix_nano: span.end_unix_nano.nil? ? nil : span.end_unix_nano.to_s,
      duration_nano: span.duration_nano,
      status: status_label(span.status_code),
      status_message: span.status_message,
      attributes: span.attributes,
      events: span.events,
      resource: span.resource,
      links: span.links,
      received_at: span.received_at.to_fs(:iso8601)
    }
  end

  def status_label(code)
    TraceSpan::STATUS_LABELS.fetch(code)
  end
end
