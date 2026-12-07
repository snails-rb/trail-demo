# Span retention. The model owns the retention window; this job applies it
# daily so a shared public token cannot grow the SQLite file without bound.
# The schedule lives in config/environment.rb.
class PruneTraceSpansJob < ActiveJob::Base
  def self.perform(_data)
    started = Time.now
    deleted = TraceSpan.prune_before!(TraceSpan.retention_cutoff)
    Snails.logger.info(
      "pruned #{deleted} spans",
      event: "trace_span.pruned",
      fields: {
        "trace_span.table" => TraceSpan.table_name,
        "trace_span.rows" => deleted,
        "trace_span.retention_days" => TraceSpan::RETENTION_DAYS,
        "snails.duration_ms" => (Time.now - started) * 1000.0
      }
    )
  end
end
