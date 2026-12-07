# One logger batch mapped to log_records rows. The batch id comes from the
# core delivery Batch, so a busy retry keeps the same upsert key instead of
# rebuilding an identity from record content.
class LogRecordBatch
  def initialize(records, batch_id:, account_id:, service:, host:)
    @records = records
    @batch_id = batch_id
    @account_id = account_id
    @service = service
    @host = host
  end

  def rows
    @records.each_with_index.map do |record, index|
      row_for(record, index)
    end
  end

  private

  def row_for(record, seq)
    resource = record.resource

    {
      account_id: @account_id,
      ts: record.time,
      service: resource.fetch("service.name", @service),
      host: resource.fetch("host.name", @host),
      pid: resource.fetch("process.pid", Process.pid),
      level: record.severity.to_s,
      event: record.event,
      request_id: record.fields["snails.request_id"],
      trace_id: record.trace_id,
      span_id: record.span_id,
      message: record.body,
      fields: stored_fields(record),
      batch_id: @batch_id,
      seq: seq,
      schema_version: Snails::Logger::Record::SCHEMA_VERSION
    }
  end

  # The field bag the row stores. Resource values that the log table has
  # dedicated columns for stay out of the bag; the record's caller and context
  # fields stay queryable. Request id and schema version also have dedicated
  # columns but stay in the bag for the log views and existing readers.
  def stored_fields(record)
    fields = record.fields.merge(resource_fields(record.resource))
    exception = exception_fields(record)
    exception.empty? ? fields : fields.merge(exception)
  end

  # The resource values the log table has dedicated columns for stay out of
  # the field bag; the rest (version, revision, environment) stay queryable.
  def resource_fields(resource)
    resource.reject { |key, _value| [ "service.name", "host.name", "process.pid" ].include?(key) }
  end

  # The record keeps the failure outside its field bag; the log table has no
  # exception columns, so the three scalar fields go into the bag.
  def exception_fields(record)
    fields = {}
    type = record.exception_type
    message = record.exception_message
    stacktrace = record.exception_stacktrace
    fields["exception.type"] = type unless type.nil?
    fields["exception.message"] = message unless message.nil?
    fields["exception.stacktrace"] = stacktrace unless stacktrace.nil?
    fields
  end
end
