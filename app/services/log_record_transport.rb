# The app's local log sink. The logger hands this object a batch of kept
# records; the batch maps them to log_records rows and the model upserts them.
# Internal traffic is dropped before this point by InternalLogFilter.
class LogRecordTransport
  def initialize(account_id: LogRecord::DEMO_ACCOUNT_ID, service: "trail-demo", host: "trail-demo")
    @account_id = account_id
    @service = service
    @host = host
  end

  def deliver(batch)
    return if batch.records.empty?

    rows = LogRecordBatch.new(
      batch.records,
      batch_id: batch.id,
      account_id: @account_id,
      service: @service,
      host: @host
    ).rows
    LogRecord.insert_rows!(rows)
  end
end
