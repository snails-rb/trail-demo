# OTLP traces ingest contract: the receiver stores the framework fixture,
# rejects bad auth, envelope, limits, and spans loudly, and serves the stored
# trace by id. Cases run against a live server; the database checks read the
# same test SQLite file.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class TracesIngestTest < Snails::Harness::IntegrationTest
    include SessionHelper

    GOLDEN = File.expand_path("fixtures/otlp_traces_golden.json", __dir__)
    TRACE_ID = "0af7651916cd43dd8448eb211c80319c"
    ROOT_SPAN_ID = "b7ad6b7169203331"
    CHILD_SPAN_ID = "00f067aa0ba902b7"

    def tables
      [ "trace_spans" ]
    end

    def json_headers(token = IngestToken::TEST_TOKEN)
      {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer " + token
      }
    end

    def golden
      JSON.parse(File.read(GOLDEN))
    end

    # Store one trace from the golden shape with a controlled root start,
    # duration, status, service, and operation. The child span and events move
    # with the root so the trace stays internally consistent.
    def store_trace(trace_id:, root_start_nano:, root_duration_nano:, service:, operation:, root_status_code:)
      rows = OtlpTracesDecoder.new(golden).rows
      root = rows.find { |row| row["parent_span_id"].nil? }
      offset = root_start_nano - root["start_unix_nano"].to_i

      rows.each do |row|
        row["trace_id"] = trace_id
        row["service"] = service
        row["resource"]["service.name"] = service
        row["start_unix_nano"] = row["start_unix_nano"].to_i + offset
        row["end_unix_nano"] = row["end_unix_nano"].to_i + offset
        row["events"].each do |event|
          time = event["timeUnixNano"]
          event["timeUnixNano"] = time.to_i + offset unless time.nil?
        end
      end

      root["name"] = operation
      root["status_code"] = root_status_code
      root["end_unix_nano"] = root["start_unix_nano"].to_i + root_duration_nano
      TraceSpan.insert_rows!(rows)
    end

    # A raw-body POST so the body-limit and content-type cases do not pass
    # through the harness's JSON encoder.
    def post_raw(path, body, headers)
      uri = URI(@base_url)
      http = Net::HTTP.new(uri.host, uri.port)
      request = Net::HTTP::Post.new(path)
      headers.each { |name, value| request[name] = value }
      request["Host"] = @host unless @host.nil? || @host.empty?
      request.body = body
      response = http.request(request)
      @response = Snails::Harness::Response.new(response.code.to_i, response.body, response)
    end

    def ingest(payload)
      post("/v1/traces", params: payload, headers: json_headers, as: :json)
    end

    test "accepts the OTLP traces fixture from the snails framework and stores its spans" do
      ingest(golden)
      assert_response(:ok)
      assert_equal(2, TraceSpan.count)

      root = TraceSpan.spans_for_trace(TRACE_ID)[0]
      assert_equal("GET /posts/:id", root.name)
      assert_equal("server", root.kind)
      assert_equal(1, root.status_code)
      assert_equal(200, root.attributes["http.response.status_code"])
      # The model reads the stored 64-bit nanos without a SQL cast.
      assert_equal(1_760_000_000_123_456_000, root.start_unix_nano)
      assert_equal(1_760_000_000_129_999_000, root.end_unix_nano)
      assert_equal(6_543_000, root.duration_nano)

      child = TraceSpan.spans_for_trace(TRACE_ID)[1]
      assert_equal("SELECT posts", child.name)
      assert_equal("client", child.kind)
      assert_equal(2, child.status_code)
      assert_equal("db failed", child.status_message)
    end

    test "rejects a missing or wrong bearer token" do
      post("/v1/traces", params: golden, headers: { "Content-Type" => "application/json" }, as: :json)
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])

      post("/v1/traces", params: golden, headers: json_headers("wrong-token"), as: :json)
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])
    end

    # A proxy adds any X-Forwarded-* header; that request is external, so the
    # demo closes it with an empty 404 before auth when loopback-only ingest is
    # on.
    test "rejects a proxied ingest request when loopback only is on" do
      {
        "X-Forwarded-For" => "203.0.113.10",
        "X-Forwarded-Proto" => "https",
        "X-Forwarded-Host" => "trail-demo.example"
      }.each do |header, value|
        post("/v1/traces", params: golden, headers: json_headers.merge(header => value), as: :json)
        assert_response(:not_found)
        assert_equal("", @response.body)
      end
    end

    test "accepts a lowercase bearer scheme" do
      post("/v1/traces", params: golden, headers: {
        "Content-Type" => "application/json",
        "Authorization" => "bearer " + IngestToken::TEST_TOKEN
      }, as: :json)
      assert_response(:ok)
    end

    test "rejects a non-JSON content type" do
      post_raw("/v1/traces", JSON.generate(golden), {
        "Content-Type" => "text/plain",
        "Authorization" => "Bearer " + IngestToken::TEST_TOKEN
      })
      assert_response(:unsupported_media_type)
    end

    test "rejects invalid JSON" do
      post_raw("/v1/traces", "{", json_headers)
      assert_response(:bad_request)
    end

    test "rejects a body without the OTLP envelope" do
      ingest({ "not" => "otlp" })
      assert_response(:bad_request)
      assert_equal(true, @response.parsed_body["error"].include?("resourceSpans"))
    end

    test "accepts an empty OTLP batch" do
      ingest({ "resourceSpans" => [] })
      assert_response(:ok)
      assert_equal(0, TraceSpan.count)
    end

    test "rejects a malformed attribute entry" do
      broken = JSON.parse(JSON.generate(golden))
      broken["resourceSpans"][0]["scopeSpans"][0]["spans"][0]["attributes"] = [
        { "key" => "broken", "value" => "not-an-object" }
      ]
      ingest(broken)
      assert_response(:bad_request)
      assert_equal(true, @response.parsed_body["error"].include?("attribute"))
    end

    test "rejects a body over the byte limit" do
      padding = "x" * (5 * 1024 * 1024)
      body = "{\"resourceSpans\":[],\"padding\":\"" + padding + "\"}"
      post_raw("/v1/traces", body, json_headers)
      assert_response(:content_too_large)
    end

    test "rejects a request over the OTLP span limit" do
      spans = []
      index = 0
      while index <= 10_000
        spans << {
          "traceId" => TRACE_ID,
          "spanId" => format("%016x", index + 1),
          "name" => "span",
          "kind" => 1,
          "startTimeUnixNano" => "1000000000",
          "endTimeUnixNano" => "1000000001"
        }
        index += 1
      end
      payload = {
        "resourceSpans" => [ {
          "resource" => {
            "attributes" => [ { "key" => "service.name", "value" => { "stringValue" => "trail-demo" } } ]
          },
          "scopeSpans" => [ { "spans" => spans } ]
        } ]
      }
      ingest(payload)
      assert_response(:content_too_large)
    end

    test "rejects a span with invalid values" do
      broken = JSON.parse(JSON.generate(golden))
      broken["resourceSpans"][0]["scopeSpans"][0]["spans"][0]["traceId"] = "not-hex"
      ingest(broken)
      assert_response(:unprocessable_content)
      assert_equal(true, @response.parsed_body["error"].include?("invalid"))
    end

    # The decoder keeps the wire shape and the form's declared type rejects a
    # collection. It must not stringify the collection into a trace id.
    test "rejects a span id with a collection shape" do
      broken = JSON.parse(JSON.generate(golden))
      broken["resourceSpans"][0]["scopeSpans"][0]["spans"][0]["traceId"] = [ TRACE_ID ]
      ingest(broken)
      assert_response(:unprocessable_content)
      assert_equal(true, @response.parsed_body["error"].include?("Trace must be a String"))
    end

    test "rejects a span with an invalid link" do
      broken = JSON.parse(JSON.generate(golden))
      broken["resourceSpans"][0]["scopeSpans"][0]["spans"][1]["links"][0]["spanId"] = "not-hex"
      ingest(broken)
      assert_response(:unprocessable_content)
      assert_equal(true, @response.parsed_body["error"].include?("span ids"))
    end

    test "serves the trace list and trace detail" do
      ingest(golden)
      assert_response(:ok)

      get("/traces", headers: session_headers)
      assert_response(:ok)
      traces = @response.parsed_body["traces"]
      assert_equal(1, traces.length)
      assert_equal(TRACE_ID, traces[0]["trace_id"])
      assert_equal(2, traces[0]["span_count"])
      assert_equal(1, traces[0]["error_count"])
      assert_equal("ok", traces[0]["status"])
      assert_equal("1760000000123456000", traces[0]["start_unix_nano"])
      assert_equal(6_543_000, traces[0]["duration_nano"])
      assert_equal(false, traces[0]["internal"])

      assert_equal(2, TraceSpan.spans_for_trace(TRACE_ID).length)

      get("/traces/" + TRACE_ID, headers: session_headers)
      assert_response(:ok)
      assert_equal(false, @response.parsed_body["internal"])
      spans = @response.parsed_body["spans"]
      assert_equal(2, spans.length)
      assert_equal(ROOT_SPAN_ID, spans[0]["span_id"])
      assert_equal("server", spans[0]["kind"])
      assert_equal("ok", spans[0]["status"])
      assert_equal("1760000000123456000", spans[0]["start_unix_nano"])
      assert_equal("1760000000129999000", spans[0]["end_unix_nano"])
      assert_equal(6_543_000, spans[0]["duration_nano"])
      assert_equal(true, spans[0]["received_at"].end_with?("+00:00"))
      assert_equal("payment.attempt", spans[0]["events"][0]["name"])
      assert_equal([], spans[0]["links"])
      assert_equal(CHILD_SPAN_ID, spans[1]["span_id"])
      assert_equal(ROOT_SPAN_ID, spans[1]["parent_span_id"])
      assert_equal("error", spans[1]["status"])
      assert_equal("db failed", spans[1]["status_message"])
      assert_equal(TRACE_ID, spans[1]["links"][0]["trace_id"])
      assert_equal(ROOT_SPAN_ID, spans[1]["links"][0]["span_id"])
      assert_equal("test-link", spans[1]["links"][0]["attributes"]["link.kind"])
    end

    test "filters the trace list by service and limit" do
      ingest(golden)
      assert_response(:ok)

      get("/traces", params: { "service" => "other" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(0, @response.parsed_body["traces"].length)

      get("/traces", params: { "service" => "example-service", "limit" => "1" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
    end

    # A scalar filter that arrives as an array or object is a bad request,
    # not a string to filter on. The parser keeps the shape; the query rejects
    # it before the SQL runs.
    test "rejects a scalar filter with a collection shape" do
      ingest(golden)
      assert_response(:ok)

      get("/traces", params: { "service[]" => "example-service" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("service must be a String", @response.parsed_body["error"])

      get("/traces", params: { "service[x]" => "example-service" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("service must be a String", @response.parsed_body["error"])

      get("/traces", params: { "limit[]" => "1" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("limit must be an Integer", @response.parsed_body["error"])

      get("/traces", params: { "include_internal[]" => "true" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("include_internal must be a Boolean", @response.parsed_body["error"])
    end

    test "filters the trace list by root error and any error" do
      ingest(golden)
      assert_response(:ok)

      get("/traces", params: { "error_scope" => "root" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(0, @response.parsed_body["traces"].length)

      get("/traces", params: { "error_scope" => "any" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal("ok", @response.parsed_body["traces"][0]["status"])
      assert_equal(1, @response.parsed_body["traces"][0]["error_count"])

      get("/traces", params: { "error_scope" => "bogus" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("error_scope must be root or any", @response.parsed_body["error"])
    end

    test "filters the trace list by time range" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      recent_id = "1" * 32
      old_id = "2" * 32
      store_trace(
        trace_id: recent_id,
        root_start_nano: now_nano - (10 * 60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )
      store_trace(
        trace_id: old_id,
        root_start_nano: now_nano - (2 * 60 * 60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "billing-worker",
        operation: "POST /orders",
        root_status_code: 1
      )

      get("/traces", params: { "range" => "1h" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(recent_id, @response.parsed_body["traces"][0]["trace_id"])

      get("/traces", params: { "range" => "24h" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(2, @response.parsed_body["traces"].length)

      get("/traces", params: { "range" => "bogus" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("range must be 15m, 1h, 24h, or 7d", @response.parsed_body["error"])
    end

    test "filters the trace list by duration" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      fast_id = "3" * 32
      slow_id = "4" * 32
      store_trace(
        trace_id: fast_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 50_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )
      store_trace(
        trace_id: slow_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 1_500_000_000,
        service: "billing-worker",
        operation: "POST /orders",
        root_status_code: 1
      )

      get("/traces", params: { "min_duration_ms" => "1000" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(slow_id, @response.parsed_body["traces"][0]["trace_id"])

      get("/traces", params: { "max_duration_ms" => "200" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(fast_id, @response.parsed_body["traces"][0]["trace_id"])

      get("/traces", params: { "min_duration_ms" => "1000", "max_duration_ms" => "200" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("min_duration_ms must be less than or equal to max_duration_ms", @response.parsed_body["error"])

      get("/traces", params: { "min_duration_ms" => "abc" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("min_duration_ms must be an Integer", @response.parsed_body["error"])

      get("/traces", params: { "max_duration_ms" => "604800001" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal(
        "max_duration_ms must be at most 604800000 (7 days in milliseconds)",
        @response.parsed_body["error"]
      )
    end

    test "filters the trace list by root status and operation" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      checkout_id = "5" * 32
      orders_id = "6" * 32
      store_trace(
        trace_id: checkout_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )
      store_trace(
        trace_id: orders_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "orders-api",
        operation: "POST /orders",
        root_status_code: 2
      )

      get("/traces", params: { "status" => "ok" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(checkout_id, @response.parsed_body["traces"][0]["trace_id"])

      get("/traces", params: { "status" => "error" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(orders_id, @response.parsed_body["traces"][0]["trace_id"])

      get("/traces", params: { "status" => "unset" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(0, @response.parsed_body["traces"].length)

      get("/traces", params: { "operation" => "GET /checkout/:id" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(checkout_id, @response.parsed_body["traces"][0]["trace_id"])

      get("/traces", params: { "operation" => "POST /orders" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(orders_id, @response.parsed_body["traces"][0]["trace_id"])
    end

    test "pages the trace list with a cursor" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      first_id = "7" * 32
      second_id = "8" * 32
      third_id = "9" * 32
      store_trace(
        trace_id: first_id,
        root_start_nano: now_nano - (3 * 60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )
      store_trace(
        trace_id: second_id,
        root_start_nano: now_nano - (2 * 60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )
      store_trace(
        trace_id: third_id,
        root_start_nano: now_nano - (1 * 60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )

      get("/traces", params: { "limit" => "1" }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(third_id, @response.parsed_body["traces"][0]["trace_id"])
      cursor = @response.parsed_body["next_cursor"]
      assert_equal(true, cursor.is_a?(String))

      get("/traces", params: { "limit" => "1", "cursor" => cursor }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(second_id, @response.parsed_body["traces"][0]["trace_id"])
      cursor = @response.parsed_body["next_cursor"]
      assert_equal(true, cursor.is_a?(String))

      get("/traces", params: { "limit" => "1", "cursor" => cursor }, headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
      assert_equal(first_id, @response.parsed_body["traces"][0]["trace_id"])
      assert_equal(nil, @response.parsed_body["next_cursor"])
    end

    # Trail's own reads are hidden by default so the first page is the
    # demo's work. The include_internal switch reveals the stored rows for a
    # framework inspection, and the summary marks them.
    test "hides internal traces unless include_internal is set" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      user_id = "c" * 32
      internal_id = "d" * 32
      store_trace(
        trace_id: user_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "trail-demo",
        operation: "POST /demo/traffic",
        root_status_code: 1
      )
      store_trace(
        trace_id: internal_id,
        root_start_nano: now_nano - (30 * 1_000_000_000),
        root_duration_nano: 2_000_000,
        service: "trail-demo",
        operation: "GET /up",
        root_status_code: 1
      )

      get("/traces", headers: session_headers)
      assert_response(:ok)
      traces = @response.parsed_body["traces"]
      assert_equal(1, traces.length)
      assert_equal(user_id, traces[0]["trace_id"])
      assert_equal(false, traces[0]["internal"])
      assert_equal([ "trail-demo" ], @response.parsed_body["facets"]["services"])
      assert_equal([ "POST /demo/traffic" ], @response.parsed_body["facets"]["operations"])

      get("/traces", params: { "include_internal" => "true" }, headers: session_headers)
      assert_response(:ok)
      traces = @response.parsed_body["traces"]
      assert_equal(2, traces.length)
      internal = traces.find { |trace| trace["trace_id"] == internal_id }
      assert_equal(true, internal["internal"])
      assert_equal(
        [ "GET /up", "POST /demo/traffic" ],
        @response.parsed_body["facets"]["operations"]
      )

      get("/traces/" + internal_id, headers: session_headers)
      assert_response(:ok)
      assert_equal(true, @response.parsed_body["internal"])

      get("/traces", params: { "include_internal" => "bogus" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("include_internal must be a Boolean", @response.parsed_body["error"])
    end

    # A root database span on an internal table is hidden by exact name or
    # suffix, and a similarly named table is not internal.
    test "matches internal table roots by exact name or suffix" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      exact_id = "e" * 32
      suffix_id = "f" * 32
      lookalike_id = "1" * 32
      store_trace(
        trace_id: exact_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 2_000_000,
        service: "trail-demo",
        operation: "log_records",
        root_status_code: 1
      )
      store_trace(
        trace_id: suffix_id,
        root_start_nano: now_nano - (30 * 1_000_000_000),
        root_duration_nano: 2_000_000,
        service: "trail-demo",
        operation: "SELECT log_records",
        root_status_code: 1
      )
      store_trace(
        trace_id: lookalike_id,
        root_start_nano: now_nano - (10 * 1_000_000_000),
        root_duration_nano: 2_000_000,
        service: "trail-demo",
        operation: "SELECT logXrecords",
        root_status_code: 1
      )

      get("/traces", headers: session_headers)
      assert_response(:ok)
      traces = @response.parsed_body["traces"]
      assert_equal(1, traces.length)
      assert_equal(lookalike_id, traces[0]["trace_id"])
      assert_equal(false, traces[0]["internal"])

      get("/traces", params: { "include_internal" => "true" }, headers: session_headers)
      assert_response(:ok)
      traces = @response.parsed_body["traces"]
      assert_equal(3, traces.length)
      assert_equal(true, traces.find { |trace| trace["trace_id"] == exact_id }["internal"])
      assert_equal(true, traces.find { |trace| trace["trace_id"] == suffix_id }["internal"])
      assert_equal(false, traces.find { |trace| trace["trace_id"] == lookalike_id }["internal"])
    end

    test "returns service and operation facets" do
      now_nano = Time.now.utc.to_i * 1_000_000_000
      checkout_id = "a" * 32
      orders_id = "b" * 32
      store_trace(
        trace_id: checkout_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "checkout-api",
        operation: "GET /checkout/:id",
        root_status_code: 1
      )
      store_trace(
        trace_id: orders_id,
        root_start_nano: now_nano - (60 * 1_000_000_000),
        root_duration_nano: 100_000_000,
        service: "orders-api",
        operation: "POST /orders",
        root_status_code: 1
      )

      get("/traces", headers: session_headers)
      assert_response(:ok)
      assert_equal([ "checkout-api", "orders-api" ], @response.parsed_body["facets"]["services"])
      assert_equal([ "GET /checkout/:id", "POST /orders" ], @response.parsed_body["facets"]["operations"])

      get("/traces", params: { "service" => "checkout-api" }, headers: session_headers)
      assert_response(:ok)
      assert_equal([ "GET /checkout/:id" ], @response.parsed_body["facets"]["operations"])
    end

    test "rejects invalid search parameters" do
      get("/traces", params: { "cursor" => "not-json" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("cursor is invalid", @response.parsed_body["error"])

      get("/traces", params: { "status" => "bogus" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("status must be unset, ok, or error", @response.parsed_body["error"])

      get("/traces", params: { "limit" => "abc" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("limit must be an Integer", @response.parsed_body["error"])

      get("/traces", params: { "limit" => "0" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("limit must be between 1 and 200", @response.parsed_body["error"])

      get("/traces", params: { "limit" => "201" }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("limit must be between 1 and 200", @response.parsed_body["error"])

      get("/traces", params: { "operation" => "x" * 300 }, headers: session_headers)
      assert_response(:bad_request)
      assert_equal("operation is too long", @response.parsed_body["error"])
    end

    # A query field the form does not declare is ignored, so an extra or
    # renamed parameter does not change the result.
    test "ignores an unknown query parameter" do
      get("/traces", params: { "bogus" => "x" }, headers: session_headers)
      assert_response(:ok)
    end

    test "answers 404 for a malformed or unknown trace id" do
      get("/traces/not-hex", headers: session_headers)
      assert_response(:not_found)

      get("/traces/" + ("0" * 32), headers: session_headers)
      assert_response(:not_found)
    end

    test "answers the CORS preflight" do
      options("/traces", headers: {
        "Origin" => SessionHelper::UI_ORIGIN,
        "Access-Control-Request-Method" => "GET"
      })
      assert_response(:no_content)
      assert_equal(SessionHelper::UI_ORIGIN, @response.headers["Access-Control-Allow-Origin"])
      assert_equal("true", @response.headers["Access-Control-Allow-Credentials"])
    end

    test "prunes spans past the retention window" do
      rows = OtlpTracesDecoder.new(golden).rows
      old = Time.now.utc - (8 * 24 * 60 * 60)
      rows.each { |row| row["received_at"] = old }
      TraceSpan.insert_rows!(rows)
      assert_equal(2, TraceSpan.count)

      deleted = TraceSpan.prune_before!(TraceSpan.retention_cutoff)
      assert_equal(2, deleted)
      assert_equal(0, TraceSpan.count)
    end
  end
end
