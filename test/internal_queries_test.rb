# The internal read-only SQL endpoint used by the private query agent. The
# cases run against a live server and seed the shared test SQLite file. The
# endpoint is server-to-server only; the test sends the internal token directly.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class InternalQueriesTest < Snails::Harness::IntegrationTest
    def tables
      [ "log_records" ]
    end

    def json_headers(token = "trail-demo-test-internal-sql-token")
      {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer " + token
      }
    end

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

    def seed_request_log(service:, request_id:, level: "info", duration_ms: 12, status: 200)
      fields = JSON.generate({
        "http.request.method" => "GET",
        "url.path" => "/posts",
        "http.response.status_code" => status,
        "snails.duration_ms" => duration_ms,
        "snails.db_ms" => 3
      })
      Sqlx::Base.write(
        "INSERT INTO log_records " \
        "(account_id, ts, service, host, pid, level, event, request_id, message, fields, batch_id, seq, schema_version) " \
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        [ 1, "2026-12-01 10:00:00.000000", service, "demo-1", 100, level,
          "request.completed", request_id, "request completed", fields, "batch-1", 1, 1 ]
      )
    end

    def seed_second_request_log(service:, request_id:)
      fields = JSON.generate({
        "http.request.method" => "GET",
        "url.path" => "/orders",
        "http.response.status_code" => 200,
        "snails.duration_ms" => 20,
        "snails.db_ms" => 4
      })
      Sqlx::Base.write(
        "INSERT INTO log_records " \
        "(account_id, ts, service, host, pid, level, event, request_id, message, fields, batch_id, seq, schema_version) " \
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        [ 1, "2026-12-01 10:00:01.000000", service, "demo-1", 100, "info",
          "request.completed", request_id, "request completed", fields, "batch-2", 1, 1 ]
      )
    end

    # A SELECT over the demo views is the agent's normal path. The response
    # carries columns, rows, and the row count.
    test "accepts a read-only query over the demo views" do
      seed_request_log(service: "demo-api", request_id: "req-1")
      post("/internal/queries", params: {
        sql: "SELECT service, COUNT(*) AS count FROM log_request GROUP BY service"
      }, headers: json_headers, as: :json)
      assert_response(:ok)
      assert_equal([ "service", "count" ], @response.parsed_body["columns"])
      assert_equal(1, @response.parsed_body["row_count"])
      assert_equal("demo-api", @response.parsed_body["rows"][0][0])
      assert_equal(1, @response.parsed_body["rows"][0][1])
    end

    # The endpoint is closed without its own token; the OTLP token does not
    # open it.
    test "rejects a missing or wrong internal SQL token" do
      post("/internal/queries", params: { sql: "SELECT 1" }, headers: {
        "Content-Type" => "application/json"
      }, as: :json)
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])

      post("/internal/queries", params: { sql: "SELECT 1" }, headers: json_headers("wrong-token"), as: :json)
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])
    end

    # The public proxy adds X-Forwarded-* headers; that request is not the
    # agent's internal call, so the route is hidden.
    test "rejects a proxied internal query with 404" do
      {
        "X-Forwarded-For" => "203.0.113.10",
        "X-Forwarded-Proto" => "https",
        "X-Forwarded-Host" => "trail-demo.example"
      }.each do |header, value|
        post("/internal/queries", params: { sql: "SELECT 1" }, headers: json_headers.merge(header => value), as: :json)
        assert_response(:not_found)
        assert_equal("not_found", @response.parsed_body["error"])
      end
    end

    # A non-JSON content type is rejected before the body is read.
    test "rejects a non-JSON content type" do
      post_raw("/internal/queries", JSON.generate({ "sql" => "SELECT 1" }), {
        "Content-Type" => "text/plain",
        "Authorization" => "Bearer trail-demo-test-internal-sql-token"
      })
      assert_response(:unsupported_media_type)
    end

    # A body over the endpoint's byte limit is rejected.
    test "rejects a body over the byte limit" do
      padding = "x" * (64 * 1024)
      post_raw("/internal/queries", "{\"sql\":\"SELECT 1\",\"padding\":\"" + padding + "\"}", {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer trail-demo-test-internal-sql-token"
      })
      assert_response(:content_too_large)
    end

    # The request shape is closed: an unknown key is a bad request before SQL.
    test "rejects an unknown request field" do
      post("/internal/queries", params: { sql: "SELECT 1", extra: "x" }, headers: json_headers, as: :json)
      assert_response(:bad_request)
      assert_equal(true, @response.parsed_body["error"].include?("unknown request field"))
    end

    # A write is rejected by the policy before the read-only connection runs.
    test "rejects a write statement" do
      post("/internal/queries", params: {
        sql: "INSERT INTO log_records (account_id) VALUES (1)"
      }, headers: json_headers, as: :json)
      assert_response(:unprocessable_content)
      assert_equal(true, @response.parsed_body["error"].include?("only SELECT"))
    end

    # The connection takes one statement; a second statement is refused even
    # when the first keyword is SELECT.
    test "rejects a multi-statement query" do
      post("/internal/queries", params: {
        sql: "SELECT 1; SELECT 2"
      }, headers: json_headers, as: :json)
      assert_response(:unprocessable_content)
      assert_equal(true, @response.parsed_body["error"].include?("only one SQL statement"))
    end

    # The row cap truncates the result and reports it; the agent can tell the
    # answer is partial.
    test "caps rows and reports truncation" do
      seed_request_log(service: "demo-api", request_id: "req-1")
      seed_second_request_log(service: "demo-search", request_id: "req-2")
      post("/internal/queries", params: {
        sql: "SELECT service FROM log_request ORDER BY ts",
        limit: 1
      }, headers: json_headers, as: :json)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["row_count"])
      assert_equal(true, @response.parsed_body["truncated"])
    end

    # A timeout below 1 s is a bad request; the service owns the range.
    test "rejects a timeout below the allowed range" do
      post("/internal/queries", params: {
        sql: "SELECT 1",
        timeout_s: 0
      }, headers: json_headers, as: :json)
      assert_response(:bad_request)
      assert_equal(true, @response.parsed_body["error"].include?("timeout_s"))
    end

    # A string limit is a bad request; it is not silently converted to an
    # integer by the controller.
    test "rejects a non-integer limit" do
      post("/internal/queries", params: {
        sql: "SELECT 1",
        limit: "5"
      }, headers: json_headers, as: :json)
      assert_response(:bad_request)
      assert_equal(true, @response.parsed_body["error"].include?("limit must be an Integer"))
    end

    # A missing sql is a bad request through the service policy, not a
    # NoMethodError in the controller.
    test "rejects a missing sql" do
      post("/internal/queries", params: {
        limit: 1
      }, headers: json_headers, as: :json)
      assert_response(:bad_request)
      assert_equal(true, @response.parsed_body["error"].include?("sql must be a String"))
    end
  end
end
