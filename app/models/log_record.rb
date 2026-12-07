# One stored log line of the demo app. The table is the telemetry log shape,
# so the private query agent can run the SQL it already writes. The app's log
# sink writes the rows; the log API reads them for the log panel.
#
# `ts` stays a String: the log API shows the stored naive UTC text and sends
# the same text back as the `before` cursor. Other models convert stored text
# to Time through `datetime_columns`; this reader keeps the cursor contract.
#
# Reads and writes are the app's log source; retention lives here.
class LogRecord < Sqlx::Base
  extend StorageBatch

  DEMO_ACCOUNT_ID = 1
  TAIL_COLUMNS = %w[
    account_id ts service host pid level event request_id trace_id span_id
    message fields schema_version
  ].freeze

  # The number of days the demo keeps its own log rows.
  RETENTION_DAYS = 7

  class << self
    def table_name = "log_records"

    # The `fields` column stores a JSON object as text. The core codec owns the
    # encode and decode so the write and read paths see the same logical Hash.
    def json_columns = %w[fields]

    # The storage cutoff for the log retention window. The prune job and the
    # operator read the same policy.
    def retention_cutoff
      RETENTION_DAYS.days.ago
    end

    # Validate every record, then upsert the batch. StorageBatch owns the
    # transaction and slices; the unique key makes a retried delivery
    # idempotent.
    def insert_rows!(rows)
      upsert_form_rows!(
        rows.map { |row| LogRecordForm.new(row) },
        unique_by: [ :account_id, :service, :host, :batch_id, :seq ]
      )
    end

    # The newest log row's timestamp for the health endpoint's freshness
    # field. nil when the table has no rows.
    def latest_ts
      row = row_by_sql("SELECT MAX(ts) AS latest FROM log_records")
      row.nil? ? nil : row["latest"]
    end

    # The newest log records for the log panel. The log_tail view already orders
    # by ts; a cursor is the last record's ts from the previous page.
    def tail(limit:, before: nil)
      sql = "SELECT " + TAIL_COLUMNS.join(", ") + " FROM log_tail"
      binds = []
      if !before.nil?
        sql = sql + " WHERE ts < ?"
        binds << before
      end
      sql = sql + " LIMIT ?"
      binds << limit
      find_by_sql(sql, binds)
    end

    # Delete rows older than the cutoff in bounded batches. StorageBatch owns
    # the loop and cutoff format; the account filter keeps another account's
    # rows out of this demo's retention pass.
    def prune_before!(before, account_id: DEMO_ACCOUNT_ID)
      delete_rows_before!(
        before,
        cutoff_column: "ts",
        extra_where: "account_id = ?",
        extra_binds: [ account_id ]
      )
    end
  end

  private_constant :TAIL_COLUMNS
end
