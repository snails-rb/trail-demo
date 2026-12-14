# The trace workload job. It reads the recent span count so the job trace has a
# database span, and the framework's job instrumentation adds a consumer span.
# The core propagates the enqueue trace context, so the perform span links to
# the enqueue span; the Trail UI shows the link in the span inspector.
class CountTraceSpansJob < ActiveJob::Base
  def self.perform(_data)
    count = TraceSpan.count_stored_since(2.minutes.ago)
    Snails.logger.info(
      "counted spans",
      event: "trace_span.counted",
      fields: { "trace_span.recent_count" => count }
    )
  end
end
