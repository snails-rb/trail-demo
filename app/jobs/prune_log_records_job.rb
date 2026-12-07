# Log retention. The model owns the window; this job applies it daily so the
# demo's own request and job logs do not grow without bound. The schedule
# lives in config/environment.rb.
class PruneLogRecordsJob < ActiveJob::Base
  def self.perform(_data)
    started = Time.now
    deleted = LogRecord.prune_before!(LogRecord.retention_cutoff, account_id: LogRecord::DEMO_ACCOUNT_ID)
    Snails.logger.info(
      "pruned #{deleted} log records",
      event: "log_record.pruned",
      fields: {
        "log_record.table" => LogRecord.table_name,
        "log_record.rows" => deleted,
        "log_record.retention_days" => LogRecord::RETENTION_DAYS,
        "snails.duration_ms" => (Time.now - started) * 1000.0
      }
    )
  end
end
