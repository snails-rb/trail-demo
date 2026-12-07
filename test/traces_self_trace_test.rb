# Self-tracing filter: Trail sends its own traces, but the health check, the
# OTLP ingest, and the trace-reader requests must not come back as new traces.
# Each delivery would otherwise create another delivery.
require_relative "support/test_helper"
require "fileutils"

if Snails::Harness.file_selected?
  class TracesSelfTraceTest < Snails::Harness::IntegrationTest
    include SessionHelper

    CAPTURE_PATH = File.expand_path("../tmp/test-traces.jsonl", __dir__)
    GOLDEN = File.expand_path("fixtures/otlp_traces_golden.json", __dir__)

    def tables
      [ "trace_spans", "log_records", "snails_queue_jobs", "snails_queue_occurrences" ]
    end

    # The previous case may still have one buffered batch; wait for its flush
    # and then empty the file so the next assertions start from silence.
    def setup
      FileUtils.mkdir_p(File.dirname(CAPTURE_PATH))
      sleep(1.2)
      File.write(CAPTURE_PATH, "")
    end

    def captured
      return [] unless File.exist?(CAPTURE_PATH)

      File.readlines(CAPTURE_PATH).map { |line| JSON.parse(line) }
    end

    def golden
      JSON.parse(File.read(GOLDEN))
    end

    def auth_headers
      {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer " + IngestToken::TEST_TOKEN
      }
    end

    def seed_error_log
      fields = JSON.generate({
        "http.request.method" => "GET",
        "url.path" => "/v1/checkout",
        "http.response.status_code" => 500,
        "snails.duration_ms" => 900,
        "snails.db_ms" => 10
      })
      Sqlx::Base.write(
        "INSERT INTO log_records " \
        "(account_id, ts, service, host, pid, level, event, request_id, message, fields, batch_id, seq, schema_version) " \
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        [ 1, Time.now.utc.strftime("%Y-%m-%d %H:%M:%S.%6N"), "demo-api", "demo-1", 300,
          "error", "request.failed", "err-1", "checkout failed", fields, "self-trace", 1, 1 ]
      )
    end

    test "does not send health-check or trace-reader requests back to itself" do
      get("/up")
      sleep(1.2)
      assert_equal(0, captured.length)

      get("/traces", headers: session_headers)
      sleep(1.2)
      assert_equal(0, captured.length)

      get("/traces/" + ("0" * 32), headers: session_headers)
      sleep(1.2)
      assert_equal(0, captured.length)
    end

    test "drops a route-miss 404 trace" do
      get("/no-such-route")
      assert_response(:not_found)
      sleep(1.2)
      assert_equal(0, captured.length)
    end

    test "drops the ingest request trace" do
      post("/v1/traces", params: golden, headers: auth_headers, as: :json)
      assert_response(:ok)
      sleep(1.2)
      lines = captured
      assert_equal(0, lines.count { |line| line["attributes"]["http.route"] == "/v1/traces" })
    end

    test "sends the trace workload app span, database span with SQL text, and job span back to itself" do
      post("/traces", headers: session_headers)
      assert_response(:accepted)
      sleep(2.5)
      lines = captured
      assert_equal(true, lines.any? { |line| line["name"] == "POST /traces" })
      assert_equal(true, lines.any? { |line| line["name"] == "trail.workload" })
      assert_equal(
        true,
        lines.any? do |line|
          line["name"] == "SELECT \"trace_spans\"" &&
            line["attributes"].key?("db.query.text")
        end
      )
      publish = lines.find { |line| line["name"] == "CountTraceSpansJob publish" }
      process = lines.find { |line| line["name"] == "CountTraceSpansJob process" }
      assert_equal(true, publish.is_a?(Hash))
      assert_equal(true, process.is_a?(Hash))

      linked = false
      if process.is_a?(Hash) && publish.is_a?(Hash) && process["links"].is_a?(Array)
        process["links"].each do |link|
          if link["trace_id"] == publish["trace_id"] && link["span_id"] == publish["span_id"]
            linked = true
          end
        end
      end
      assert_equal(true, linked)
    end

    # The internal SQL endpoint is trace data, not internal infrastructure.
    # Its span carries the agent's statement so the trace viewer can show the
    # SQL next to the answer.
    test "sends the internal read-only query span with the SQL statement" do
      post("/internal/queries", params: { sql: "SELECT 1 AS one" }, headers: {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer trail-demo-test-internal-sql-token"
      }, as: :json)
      assert_response(:ok)
      sleep(1.2)
      lines = captured
      assert_equal(
        true,
        lines.any? do |line|
          line["name"] == "internal.query" &&
            line["attributes"]["db.statement"] == "SELECT 1 AS one"
        end
      )
    end

    # The chat answer's trace carries the BFF request, the mock agent call, and
    # the SQL execution in one trace, so the UI can open it from the answer.
    test "sends the chat, mock agent, and SQL spans in one trace" do
      seed_error_log
      post("/v1/chat/conversations", headers: session_headers)
      assert_response(:created)
      id = @response.parsed_body["id"]

      post("/v1/chat/conversations/#{id}/messages", params: {
        message: "Which service had the most errors in the last hour?"
      }, headers: session_headers, as: :json)
      assert_response(:accepted)

      get("/v1/chat/conversations/#{id}", headers: session_headers)
      assert_response(:ok)
      message = @response.parsed_body["messages"].to_a.find { |item| item["role"] == "assistant" }
      trace_id = message["evidence"]["trace_id"]

      sleep(2.5)
      trace_lines = captured.select { |line| line["trace_id"] == trace_id }
      assert_equal(true, trace_lines.any? { |line| line["name"] == "POST /v1/chat/conversations/:id/messages" })
      assert_equal(true, trace_lines.any? { |line| line["name"] == "POST /mock-agent/v1/conversations/:id/messages" })
      assert_equal(
        true,
        trace_lines.any? do |line|
          line["name"] == "internal.query" &&
            line["attributes"]["db.statement"].is_a?(String)
        end
      )
    end
  end
end
