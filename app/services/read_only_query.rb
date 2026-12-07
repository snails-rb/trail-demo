# The app's read-only query service. This service owns the SQL policy — the
# allowed statements, row cap, wall-clock limit, and error wording. The HTTP
# endpoint and the query agent use the same policy. Execution always uses
# Sqlx::Connection.open(read_only: true); the write pool would remove the
# read-only boundary.
module ReadOnlyQuery
  DEFAULT_ROWS = 200
  MAX_ROWS = 1_000
  DEFAULT_TIMEOUT_S = 10
  MAX_TIMEOUT_S = 10
  MAX_SQL_BYTES = 8_192
  ALLOWED_KEYWORDS = [ "SELECT", "WITH", "EXPLAIN" ].freeze
  # The database clock, not the app clock, names the response time.
  NOW_SQL = "SELECT datetime('now') AS now"

  # The outcome of one read-only query. The three failure kinds keep the HTTP
  # contract explicit: `invalid?` is a bad request (400), `policy_error?` is a
  # refused statement (422), and `failed?` is an execution error (422). The
  # caller reads the row set through the same methods for every kind.
  class Result
    # Internal: use one of the four factories below.
    def initialize(kind, error, columns, rows, truncated, now, elapsed_ms)
      @kind = kind
      @error = error
      @columns = columns
      @rows = rows
      @truncated = truncated
      @now = now
      @elapsed_ms = elapsed_ms
    end

    def self.success(columns:, rows:, truncated:, now:, elapsed_ms:)
      new(:ok, nil, columns, rows, truncated, now, elapsed_ms)
    end

    def self.invalid(message)
      new(:invalid, message, [], [], false, nil, nil)
    end

    def self.policy_error(message)
      new(:policy_error, message, [], [], false, nil, nil)
    end

    def self.failed(message)
      new(:failed, message, [], [], false, nil, nil)
    end

    def ok? = @kind == :ok

    def invalid? = @kind == :invalid

    def policy_error? = @kind == :policy_error

    def failed? = @kind == :failed

    def error = @error

    def columns = @columns

    def rows = @rows

    def row_count = @rows.length

    def truncated? = @truncated

    def now = @now

    def elapsed_ms = @elapsed_ms

    private_class_method :new
  end

  # Runs one SQL statement on a read-only connection.
  def self.run(sql, limit: DEFAULT_ROWS, timeout_s: DEFAULT_TIMEOUT_S)
    limit = DEFAULT_ROWS if limit.nil?
    timeout_s = DEFAULT_TIMEOUT_S if timeout_s.nil?
    problem = validate(sql, limit, timeout_s)
    return problem unless problem.nil?

    started = Time.now
    timeout_ms = timeout_s * 1000
    begin
      Sqlx::Connection.open(read_only: true) do |conn|
        Snails.tracer.in_span(
          "internal.query",
          kind: :client,
          attributes: {
            "db.system.name" => "sqlite",
            "db.statement" => sql
          }
        ) do |span|
          now = conn.query(NOW_SQL, max_rows: 1, timeout_ms: timeout_ms).rows[0][0]
          result = conn.query(sql, max_rows: limit, timeout_ms: timeout_ms)
          span.set_status(:ok)
          Result.success(
            columns: result.columns,
            rows: result.rows,
            truncated: result.truncated?,
            now: now,
            elapsed_ms: ((Time.now - started) * 1000).to_i
          )
        end
      end
    rescue Sqlx::QueryTimeout
      Result.failed("query exceeded the " + timeout_s.to_s + " s timeout")
    rescue Sqlx::ReadOnlyError
      Result.failed("read-only connection refused the statement")
    rescue Sqlx::Busy
      Result.failed("database is busy; retry the query")
    rescue ArgumentError => e
      Result.failed(e.message)
    rescue RuntimeError => e
      Result.failed(failure_message(e.message))
    end
  end

  # Rejects a bad request before any SQL runs. The shape of the SQL text is a
  # policy error; the numeric limits are invalid requests.
  def self.validate(sql, limit, timeout_s)
    if !sql.is_a?(String)
      return Result.invalid("sql must be a String")
    end
    if sql.bytesize > MAX_SQL_BYTES
      return Result.policy_error("sql is longer than " + MAX_SQL_BYTES.to_s + " bytes")
    end
    keyword = first_keyword(sql)
    if keyword.empty?
      return Result.policy_error("sql must contain one statement")
    end
    if !ALLOWED_KEYWORDS.include?(keyword)
      return Result.policy_error("only SELECT, WITH, or EXPLAIN is allowed")
    end
    if !limit.is_a?(Integer)
      return Result.invalid("limit must be an Integer between 1 and " + MAX_ROWS.to_s)
    end
    if limit < 1 || limit > MAX_ROWS
      return Result.invalid("limit must be an Integer between 1 and " + MAX_ROWS.to_s)
    end
    if !timeout_s.is_a?(Integer)
      return Result.invalid("timeout_s must be an Integer between 1 and " + MAX_TIMEOUT_S.to_s)
    end
    if timeout_s < 1 || timeout_s > MAX_TIMEOUT_S
      return Result.invalid("timeout_s must be an Integer between 1 and " + MAX_TIMEOUT_S.to_s)
    end
    nil
  end

  # Reads the first keyword after leading comments and whitespace. The check is
  # policy, not SQL parsing; the read-only connection is the safety boundary.
  def self.first_keyword(sql)
    text = sql.lstrip
    while !text.empty?
      if text.start_with?("--")
        lines = text.split("\n", 2)
        text = lines.length > 1 ? lines[1].lstrip : ""
      elsif text.start_with?("/*")
        parts = text.split("*/", 2)
        text = parts.length > 1 ? parts[1].lstrip : ""
      else
        break
      end
    end
    text.split(" ", 2)[0].to_s.upcase
  end

  # The core SQL error carries an execution prefix; the endpoint and the agent
  # return the driver's message without it.
  def self.failure_message(message)
    parts = message.split("): ", 2)
    if parts.length > 1
      return parts[1]
    end
    message
  end

  private_class_method :validate, :first_keyword, :failure_message
end
