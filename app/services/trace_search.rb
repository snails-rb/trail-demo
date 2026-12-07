# The validated search window and page boundary for GET /traces. The
# controller builds a TraceSearchForm first; this object turns a valid form into
# the values the model reads. The cursor's JSON shape stays here because it is
# an opaque page token, not a query field.
class TraceSearch
  # A valid form can still carry a cursor the page boundary cannot decode.
  class Invalid < StandardError
  end

  attr_reader :from_nano, :to_nano, :before_start_nano, :before_trace_id
  attr_reader :service, :operation, :status_code, :error_scope
  attr_reader :min_duration_nano, :max_duration_nano, :limit, :include_internal

  # Turn a valid form into the query the model reads. An absent range means
  # the whole retention window; the UI sends a range explicitly so the list
  # shows the recent window. A cursor carries the window from the first page,
  # so later pages do not drift as the relative range moves.
  def self.from_form(form, now: Time.now.utc)
    cursor = form.cursor
    if cursor.nil?
      from_nano, to_nano = range_window(form.range, now)
      before_start_nano = nil
      before_trace_id = nil
    else
      from_nano, to_nano, before_start_nano, before_trace_id = cursor_window(cursor)
    end

    new(
      from_nano: from_nano,
      to_nano: to_nano,
      before_start_nano: before_start_nano,
      before_trace_id: before_trace_id,
      service: form.service,
      operation: form.operation,
      status_code: status_code(form.status),
      error_scope: form.error_scope,
      min_duration_nano: nanos(form.min_duration_ms),
      max_duration_nano: nanos(form.max_duration_ms),
      limit: form.limit,
      include_internal: form.include_internal
    )
  end

  # The number of rows to fetch: one more than the page limit, so the caller
  # can tell whether another page exists.
  def fetch_limit
    @limit + 1
  end

  # The cursor for the next page. It carries the window and the last row's
  # start and trace id so the next request resumes exactly after that row.
  def next_cursor(row)
    JSON.generate({
      "from_nano" => @from_nano,
      "to_nano" => @to_nano,
      "before_start_nano" => row["start_unix_nano"],
      "before_trace_id" => row["trace_id"]
    })
  end

  private_class_method :new

  def initialize(from_nano:, to_nano:, before_start_nano:, before_trace_id:,
                 service:, operation:, status_code:, error_scope:,
                 min_duration_nano:, max_duration_nano:, limit:, include_internal:)
    @from_nano = from_nano
    @to_nano = to_nano
    @before_start_nano = before_start_nano
    @before_trace_id = before_trace_id
    @service = service
    @operation = operation
    @status_code = status_code
    @error_scope = error_scope
    @min_duration_nano = min_duration_nano
    @max_duration_nano = max_duration_nano
    @limit = limit
    @include_internal = include_internal
  end

  def self.range_window(value, now)
    return [ nil, nil ] if value.nil?

    seconds = TraceSearchForm::RANGE_SECONDS[value]
    raise Invalid, "range must be 15m, 1h, 24h, or 7d" if seconds.nil?

    to_nano = now.to_i * 1_000_000_000
    [ to_nano - (seconds * 1_000_000_000), to_nano ]
  end

  def self.cursor_window(cursor)
    begin
      decoded = JSON.parse(cursor)
    rescue StandardError
      raise Invalid, "cursor is invalid"
    end

    unless decoded.is_a?(Hash)
      raise Invalid, "cursor is invalid"
    end

    from_nano = cursor_nano(decoded["from_nano"])
    to_nano = cursor_nano(decoded["to_nano"])
    if !from_nano.nil? && !to_nano.nil? && from_nano > to_nano
      raise Invalid, "cursor is invalid"
    end

    before_start_nano = decoded["before_start_nano"]
    before_trace_id = decoded["before_trace_id"]
    unless before_start_nano.is_a?(Integer) && before_start_nano > 0
      raise Invalid, "cursor is invalid"
    end
    unless before_trace_id.is_a?(String) && TraceSpan::TRACE_ID_PATTERN.match?(before_trace_id)
      raise Invalid, "cursor is invalid"
    end

    [ from_nano, to_nano, before_start_nano, before_trace_id ]
  end

  def self.cursor_nano(value)
    return nil if value.nil?
    unless value.is_a?(Integer) && value >= 0
      raise Invalid, "cursor is invalid"
    end

    value
  end

  def self.status_code(value)
    return nil if value.nil?

    TraceSpan.status_code_for(value)
  end

  def self.nanos(milliseconds)
    return nil if milliseconds.nil?

    milliseconds * 1_000_000
  end

  private_class_method :range_window, :cursor_window, :cursor_nano,
                       :status_code, :nanos
end
