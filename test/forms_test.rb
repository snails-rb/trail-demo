# Form storage-boundary contract: a declared attribute type rejects a value of
# another shape instead of converting it with to_s. The cases call the real
# forms; they add no HTTP or database boundary of their own.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class FormsTest < Snails::Harness::IntegrationTest
    # A complete log row whose fields pass the declared types and rules; a
    # case overrides only the column it exercises.
    def log_row(overrides = {})
      {
        "account_id" => 1,
        "ts" => Time.now.utc,
        "service" => "trail-demo",
        "host" => "trail-demo",
        "pid" => 1,
        "level" => "info",
        "event" => "demo.event",
        "message" => "hello",
        "fields" => {},
        "batch_id" => "log-test",
        "seq" => 0,
        "schema_version" => 1
      }.merge(overrides)
    end

    # A collection where a trace id belongs is a type error, not a stringified
    # id. The decoder keeps the shape and the form's declared type rejects it.
    test "rejects a collection where a span id belongs" do
      form = TraceSpanForm.new({
        "trace_id" => [ "0af7651916cd43dd8448eb211c80319c" ],
        "span_id" => "b7ad6b7169203331"
      })
      assert_equal(false, form.valid?)
      assert_equal(true, form.errors.full_messages.include?("Trace must be a String"))
    end

    # Numeric log identities are rejected instead of being stored as their
    # decimal text. The form checks the declared types before any rule runs.
    test "rejects numeric log identities" do
      form = LogRecordForm.new(log_row(
        "service" => 123,
        "host" => 456,
        "batch_id" => 789
      ))
      assert_equal(false, form.valid?)
      messages = form.errors.full_messages
      assert_equal(true, messages.include?("Service must be a String"))
      assert_equal(true, messages.include?("Host must be a String"))
      assert_equal(true, messages.include?("Batch must be a String"))
    end

    # A whitespace-only cursor is absent, not a stored timestamp to compare
    # against.
    test "log query form normalizes a whitespace cursor" do
      form = LogQueryForm.new({ "before" => " " })
      assert_equal(true, form.valid?)
      assert_equal(nil, form.before)
    end

    # A link id keeps the wire shape. The form rejects a collection instead of
    # passing it through to_s and matching or storing a stringified id.
    test "rejects a link id with the wrong shape" do
      form = TraceSpanForm.new({
        "trace_id" => "0af7651916cd43dd8448eb211c80319c",
        "span_id" => "b7ad6b7169203331",
        "service" => "example-service",
        "host" => "example-host",
        "name" => "GET /posts",
        "kind" => "server",
        "start_unix_nano" => 1,
        "links" => [
          {
            "trace_id" => [ "0af7651916cd43dd8448eb211c80319c" ],
            "span_id" => "b7ad6b7169203331",
            "attributes" => {}
          }
        ]
      })
      assert_equal(false, form.valid?)
      assert_equal(true, form.errors.full_messages.include?("Links trace ids must be 32 lowercase hex characters"))
    end

    # The log form's numeric columns use numericality: a zero account id,
    # negative seq, zero schema version, and zero pid report the bound message.
    test "rejects out-of-range log counts" do
      account = LogRecordForm.new(log_row("account_id" => 0))
      assert_equal(false, account.valid?)
      assert_equal(true, account.errors.full_messages.include?("Account must be greater than 0"))

      seq = LogRecordForm.new(log_row("seq" => -1))
      assert_equal(false, seq.valid?)
      assert_equal(true, seq.errors.full_messages.include?("Seq must be greater than or equal to 0"))

      schema = LogRecordForm.new(log_row("schema_version" => 0))
      assert_equal(false, schema.valid?)
      assert_equal(true, schema.errors.full_messages.include?("Schema version must be greater than or equal to 1"))

      pid = LogRecordForm.new(log_row("pid" => 0))
      assert_equal(false, pid.valid?)
      assert_equal(true, pid.errors.full_messages.include?("Pid must be greater than 0"))
    end

    # The trace start timestamp is a positive integer through numericality.
    test "rejects a non-positive trace start" do
      form = TraceSpanForm.new({
        "trace_id" => "0af7651916cd43dd8448eb211c80319c",
        "span_id" => "b7ad6b7169203331",
        "service" => "example-service",
        "host" => "example-host",
        "name" => "GET /posts",
        "kind" => "server",
        "start_unix_nano" => 0
      })
      assert_equal(false, form.valid?)
      assert_equal(true, form.errors.full_messages.include?("Start unix nano must be greater than 0"))
    end

    # The query form defaults the page limit and the internal switch, and
    # normalizes blank optional strings to nil. An unknown input key is
    # ignored; a bad flag or an out-of-range limit answers a field error.
    test "query form defaults and rules" do
      empty = TraceSearchForm.new({ "bogus" => "x" })
      assert_equal(true, empty.valid?)
      assert_equal(50, empty.limit)
      assert_equal(false, empty.include_internal)
      assert_equal(nil, empty.service)
      assert_equal(nil, empty.range)

      blank = TraceSearchForm.new({ "service" => "", "range" => "", "cursor" => "" })
      assert_equal(true, blank.valid?)
      assert_equal(nil, blank.service)
      assert_equal(nil, blank.range)
      assert_equal(nil, blank.cursor)

      whitespace = TraceSearchForm.new({ "service" => " ", "range" => " ", "cursor" => " " })
      assert_equal(true, whitespace.valid?)
      assert_equal(nil, whitespace.service)
      assert_equal(nil, whitespace.range)
      assert_equal(nil, whitespace.cursor)

      low = TraceSearchForm.new({ "limit" => "0" })
      assert_equal(false, low.valid?)
      assert_equal([ "limit must be between 1 and 200" ], low.errors.full_messages)

      high = TraceSearchForm.new({ "limit" => "201" })
      assert_equal(false, high.valid?)
      assert_equal([ "limit must be between 1 and 200" ], high.errors.full_messages)

      flag = TraceSearchForm.new({ "include_internal" => "yes" })
      assert_equal(false, flag.valid?)
      assert_equal([ "include_internal must be a Boolean" ], flag.errors.full_messages)
    end

    # A storage-boundary form reads every field through the core Form#to_h
    # reader; a form may declare the stored attributes field by its own name.
    test "storage forms read their declared attributes" do
      log = LogRecordForm.new(log_row("fields" => { "z" => "last", "a" => "first" }))
      assert_equal(true, log.valid?)
      values = log.to_h
      assert_equal(
        log.class.field_names.map { |name| name.to_sym },
        values.keys
      )
      assert_equal({ "a" => "first", "z" => "last" }, values[:fields])

      span = TraceSpanForm.new({ "attributes" => { "http.request.method" => "GET" } })
      assert_equal({ "http.request.method" => "GET" }, span.attributes)
      span_values = span.to_h
      assert_equal(
        span.class.field_names.map { |name| name.to_sym },
        span_values.keys
      )
      assert_equal({ "http.request.method" => "GET" }, span_values[:attributes])

      empty_span = TraceSpanForm.new({})
      assert_equal({}, empty_span.attributes)
    end

    # A cross-field rule compares only typed values. A non-integer duration
    # reports its type error alone; a valid pair compares by value.
    test "query form cross-field rule reads input type" do
      bad = TraceSearchForm.new({ "min_duration_ms" => "abc", "max_duration_ms" => "5" })
      assert_equal(false, bad.valid?)
      assert_equal([ "min_duration_ms must be an Integer" ], bad.errors.full_messages)

      reversed = TraceSearchForm.new({ "min_duration_ms" => "5", "max_duration_ms" => "1" })
      assert_equal(false, reversed.valid?)
      assert_equal(
        [ "min_duration_ms must be less than or equal to max_duration_ms" ],
        reversed.errors.full_messages
      )

      ordered = TraceSearchForm.new({ "min_duration_ms" => "1", "max_duration_ms" => "5" })
      assert_equal(true, ordered.valid?)
    end
  end
end
