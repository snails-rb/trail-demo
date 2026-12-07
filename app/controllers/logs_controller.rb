# The log API for the demo's log panel. The app's log sink writes the rows;
# this endpoint reads the newest ones through the log_tail view. A page is the
# last row's timestamp, so the client can load older rows without a cursor
# format of its own.
#
# The endpoint is an internal request: the log sink drops its own request
# log and TrailTracePolicy drops its trace, so reading logs does not create
# more logs.
class LogsController < ApplicationController
  include SessionAuth

  before_action :authenticate_session!

  # GET /logs — the newest rows, newest first. A caller sends the last ts as
  # `before` for the next page. The logger flush makes the rows from the
  # previous request visible before the read; the current request's own line
  # is filtered and would not appear anyway.
  def index
    form = LogQueryForm.new(params)
    unless form.valid?
      render(json: { error: form.errors.full_messages.join(", ") }, status: :bad_request)
      return
    end

    Snails.logger.flush
    records = LogRecord.tail(limit: form.limit, before: form.before)
    render(json: { logs: records.map { |record| log_json(record) } })
  end

  private

  def log_json(record)
    {
      ts: record.ts,
      service: record.service,
      host: record.host,
      pid: record.pid,
      level: record.level,
      event: record.event,
      request_id: record.request_id,
      trace_id: record.trace_id,
      span_id: record.span_id,
      message: record.message,
      fields: record.fields
    }
  end
end
