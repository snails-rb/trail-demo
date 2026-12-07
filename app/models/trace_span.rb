# One stored span of a trace. The table is Trail's trace store and the
# prototype for the telemetry traces backend. A span is identified by
# (trace_id, span_id), so a retried OTLP delivery upserts the same row.
#
# The model name is TraceSpan; OTLP uses the same span vocabulary, so the wire
# fields map directly to the stored columns.
#
# Reads are the trace API's source; writes and retention live here.
class TraceSpan < Sqlx::Base
  extend StorageBatch

  # The number of days the trace store keeps spans.
  RETENTION_DAYS = 7

  # OTLP kind integers and status codes, stored as their labels.
  KIND_LABELS = {
    1 => "internal",
    2 => "server",
    3 => "client",
    4 => "producer",
    5 => "consumer"
  }.freeze
  STATUS_LABELS = {
    0 => "unset",
    1 => "ok",
    2 => "error"
  }.freeze
  ERROR_STATUS_CODE = STATUS_LABELS.key("error")

  TRACE_ID_PATTERN = /\A[0-9a-f]{32}\z/
  SPAN_ID_PATTERN = /\A[0-9a-f]{16}\z/

  class << self
    def table_name = "trace_spans"

    # The JSON columns the core codec decodes on read and encodes on write.
    # The generated column module leaves these empty because SQLite has no
    # JSON column type; this declaration is the app's.
    def json_columns = %w[attributes events resource links]

    # `received_at` is stored as UTC text; the model answers a Time and the
    # API formats it. The generated column module sees TEXT only, so this
    # declaration is the app's.
    def datetime_columns = %w[received_at]

    # The storage cutoff for the retention window. The prune job and the
    # workload count read the same policy, so the window cannot drift.
    def retention_cutoff
      RETENTION_DAYS.days.ago
    end

    # The OTLP status code for a stored label, or nil when the label is
    # unknown. The search filter and the API reader share STATUS_LABELS.
    def status_code_for(label)
      STATUS_LABELS.key(label)
    end

    # Validate every decoded span, then upsert the batch. StorageBatch owns the
    # transaction and slices; the unique key makes a retried delivery
    # idempotent.
    def insert_rows!(rows)
      upsert_form_rows!(
        rows.map { |row| TraceSpanForm.new(row) },
        unique_by: [ :trace_id, :span_id ]
      )
    end

    # Every span of one trace, oldest first. The nanosecond columns are read as
    # the stored 64-bit integers; the controller formats the API's start and end
    # strings. The primary-key prefix covers the trace_id lookup, and the sort
    # uses the stored integer.
    def spans_for_trace(trace_id)
      find_by_sql(
        "SELECT " + COLUMNS.join(", ") + " FROM trace_spans " \
        "WHERE trace_id = ? ORDER BY start_unix_nano ASC",
        [ trace_id ]
      )
    end

    # One row per trace for the trace list. Only a trace with a root span is
    # visible; a child that arrived without its root stays out until retention.
    # The counts are correlated subqueries because the list is a small read,
    # not a rollup table. The nanosecond columns are the stored 64-bit integers;
    # the controller formats the summary's start string.
    #
    # The query carries the validated window, filters, and page boundary. The
    # `root` error scope reads the root status; the `any` scope asks whether
    # any span in the trace is an error. Internal roots are hidden unless the
    # caller asks for them; the cursor stays on the filtered list.
    def trace_summaries(query)
      sql = "SELECT s.trace_id, s.service, s.name, " \
            "s.start_unix_nano, s.duration_nano, " \
            "s.status_code, " \
            "(SELECT COUNT(*) FROM trace_spans c WHERE c.trace_id = s.trace_id) AS span_count, " \
            "(SELECT COUNT(*) FROM trace_spans c WHERE c.trace_id = s.trace_id AND c.status_code = " + ERROR_STATUS_CODE.to_s + ") AS error_count " \
            "FROM trace_spans s WHERE s.parent_span_id IS NULL"
      root_sql, binds = root_window_sql(query)
      sql = sql + root_sql
      if !query.service.nil?
        sql = sql + " AND s.service = ?"
        binds << query.service
      end
      if !query.operation.nil?
        sql = sql + " AND s.name = ?"
        binds << query.operation
      end
      if !query.status_code.nil?
        sql = sql + " AND s.status_code = ?"
        binds << query.status_code
      end
      if query.error_scope == "root"
        sql = sql + " AND s.status_code = " + ERROR_STATUS_CODE.to_s
      elsif query.error_scope == "any"
        sql = sql + " AND EXISTS (SELECT 1 FROM trace_spans e " \
                    "WHERE e.trace_id = s.trace_id AND e.status_code = " + ERROR_STATUS_CODE.to_s + ")"
      end
      if !query.min_duration_nano.nil?
        sql = sql + " AND s.duration_nano >= ?"
        binds << query.min_duration_nano
      end
      if !query.max_duration_nano.nil?
        sql = sql + " AND s.duration_nano <= ?"
        binds << query.max_duration_nano
      end
      if !query.before_start_nano.nil?
        sql = sql + " AND (s.start_unix_nano < ? OR " \
                    "(s.start_unix_nano = ? AND s.trace_id < ?))"
        binds << query.before_start_nano
        binds << query.before_start_nano
        binds << query.before_trace_id
      end
      sql = sql + " ORDER BY s.start_unix_nano DESC, s.trace_id DESC LIMIT ?"
      binds << query.fetch_limit
      rows_by_sql(sql, binds)
    end

    # The service and operation choices for the current time window. The
    # operation list follows the selected service; the other filters do not
    # narrow the choices, so a user can switch them without losing options.
    def trace_facets(query)
      {
        services: facet_services(query),
        operations: facet_operations(query)
      }
    end

    # Count the spans stored within the retention window. The workload shows
    # the parameterized SQL text on its database span; a literal COUNT without
    # a placeholder would show only the query summary.
    def count_stored_since(cutoff)
      row = row_by_sql(
        "SELECT COUNT(*) AS total FROM \"" + table_name + "\" WHERE received_at >= ?",
        [ cutoff ]
      )
      row.nil? ? 0 : row["total"]
    end

    # The newest stored span start for the health endpoint's freshness field.
    def latest_start
      row = row_by_sql("SELECT MAX(start_unix_nano) AS latest FROM trace_spans")
      row.nil? ? nil : row["latest"]
    end

    # Delete spans whose storage time is older than the cutoff. StorageBatch
    # owns the bounded loop and cutoff format; received_at is used instead of
    # the span start so a late-arriving batch is judged by when it reached this
    # collector.
    def prune_before!(before)
      delete_rows_before!(before, cutoff_column: "received_at")
    end

    private

    # The root-span scope shared by the list and both facet reads: internal
    # roots are hidden unless requested, and the time window is the query's.
    # The clause and its values travel together so a caller cannot append the
    # text and forget a bind.
    #
    # The request and job names are constants, so they are bound as values. A
    # root database span stores the statement summary, so a table match is an
    # exact name or a suffix; the LIKE patterns escape `_` because SQL treats
    # it as a wildcard.
    def root_window_sql(query)
      binds = []
      sql = ""
      unless query.include_internal
        names = InternalOperations.root_names
        sql = sql + " AND s.name NOT IN (" + Array.new(names.length, "?").join(", ") + ")"
        binds.concat(names)
        InternalOperations::TABLES.each do |table|
          sql = sql + " AND s.name != ?"
          binds << table
          sql = sql + " AND s.name NOT LIKE ? ESCAPE '\\'"
          binds << "% " + like_escape(table)
          sql = sql + " AND s.name NOT LIKE ? ESCAPE '\\'"
          binds << "% \"" + like_escape(table) + "\""
        end
      end
      if !query.from_nano.nil?
        sql = sql + " AND s.start_unix_nano >= ?"
        binds << query.from_nano
      end
      if !query.to_nano.nil?
        sql = sql + " AND s.start_unix_nano <= ?"
        binds << query.to_nano
      end
      [ sql, binds ]
    end

    # SQL LIKE treats `_` as any character; the table names use it literally.
    def like_escape(value)
      escaped = +""
      i = 0
      while i < value.length
        char = value[i]
        if char == "\\" || char == "%" || char == "_"
          escaped << "\\" << char
        else
          escaped << char
        end
        i += 1
      end
      escaped
    end

    def facet_services(query)
      sql = "SELECT DISTINCT s.service FROM trace_spans s WHERE s.parent_span_id IS NULL"
      root_sql, binds = root_window_sql(query)
      sql = sql + root_sql
      sql = sql + " ORDER BY s.service"
      rows_by_sql(sql, binds).map { |row| row["service"] }
    end

    def facet_operations(query)
      sql = "SELECT DISTINCT s.name FROM trace_spans s WHERE s.parent_span_id IS NULL"
      root_sql, binds = root_window_sql(query)
      sql = sql + root_sql
      if !query.service.nil?
        sql = sql + " AND s.service = ?"
        binds << query.service
      end
      sql = sql + " ORDER BY s.name"
      rows_by_sql(sql, binds).map { |row| row["name"] }
    end
  end
end
