# Log sink and log API contract: the app writes its own request and job logs
# into log_records, the log reader serves them, and Trail's own requests never
# enter the table. Cases run against a live server; the database and
# trace capture checks read the same test files.
require_relative "support/test_helper"
require "fileutils"

if Snails::Harness.file_selected?
  class LogsTest < Snails::Harness::IntegrationTest
    include SessionHelper

    CAPTURE_PATH = File.expand_path("../tmp/test-traces.jsonl", __dir__)

    def tables
      [ "log_records", "snails_queue_jobs", "snails_queue_occurrences" ]
    end

    # The previous case may still have one buffered logger batch; wait for its
    # flush and then empty the trace file so the next assertions start clean.
    def setup
      FileUtils.mkdir_p(File.dirname(CAPTURE_PATH))
      sleep(1.2)
      File.write(CAPTURE_PATH, "")
    end

    def captured
      return [] unless File.exist?(CAPTURE_PATH)

      File.readlines(CAPTURE_PATH).map { |line| JSON.parse(line) }
    end

    # Poll the log API until the request row and the count job row are visible.
    # The job runs in the app's worker after the trace response, so a fixed
    # sleep would either slow the case or race it.
    def wait_for_logs
      deadline = Time.now + 8
      logs = []
      while Time.now < deadline
        get("/logs", headers: session_headers)
        assert_response(:ok)
        logs = @response.parsed_body["logs"]
        request_row = logs.find do |log|
          log["event"] == "request.completed" &&
            log["fields"]["url.path"] == "/traces" &&
            log["fields"]["http.request.method"] == "POST"
        end
        job_row = logs.find do |log|
          log["event"] == "job.finished" &&
            log["fields"]["snails.job.name"] == "CountTraceSpansJob"
        end
        return logs if request_row.is_a?(Hash) && job_row.is_a?(Hash)
        sleep(0.2)
      end
      logs
    end

    # A kept request plus its job: the log row carries the request's trace id,
    # and the job's finish row carries the job name the agent can query.
    test "writes the app's own request log and serves it" do
      post("/traces", headers: session_headers)
      assert_response(:accepted)

      logs = wait_for_logs
      request_row = logs.find do |log|
        log["event"] == "request.completed" &&
          log["fields"]["url.path"] == "/traces" &&
          log["fields"]["http.request.method"] == "POST"
      end
      assert_equal(true, request_row.is_a?(Hash))
      trace_id = request_row["trace_id"]
      assert_equal(true, trace_id.to_s.match?(/\A[0-9a-f]{32}\z/))

      trace_lines = captured.select { |line| line["trace_id"] == trace_id }
      assert_equal(true, trace_lines.any? { |line| line["name"] == "POST /traces" })

      job_row = logs.find do |log|
        log["event"] == "job.finished" &&
          log["fields"]["snails.job.name"] == "CountTraceSpansJob"
      end
      assert_equal(true, job_row.is_a?(Hash))
    end

    # The log API is session-protected like the trace API.
    test "requires a demo session" do
      get("/logs", headers: { "Origin" => UI_ORIGIN })
      assert_response(:unauthorized)
    end

    # The health check, trace reader, trace detail, and log reader are internal
    # requests. None of them may write a log row; the log reader would create a
    # loop.
    test "drops the log reader, trace reader, and health-check requests" do
      get("/up")
      get("/traces", headers: session_headers)
      get("/traces/" + ("0" * 32), headers: session_headers)
      get("/logs", headers: session_headers)
      assert_response(:ok)

      logs = @response.parsed_body["logs"]
      assert_equal(0, logs.count { |log| log["fields"]["url.path"] == "/up" })
      assert_equal(0, logs.count { |log| log["fields"]["url.path"] == "/traces" })
      assert_equal(0, logs.count { |log| log["fields"]["url.path"].to_s.start_with?("/traces/") })
      assert_equal(0, logs.count { |log| log["fields"]["url.path"] == "/logs" })
    end

    # A cursor is one timestamp string; any other string or a collection
    # shape is a bad request.
    test "rejects an invalid before cursor" do
      get("/logs", params: { "before" => "not-a-time" }, headers: session_headers)
      assert_response(:bad_request)

      get("/logs", params: { "before[]" => "2026-12-03 00:00:00" }, headers: session_headers)
      assert_response(:bad_request)
    end

    # A limit outside 1..200 is a bad request; it is not clamped to the
    # default or the maximum.
    test "rejects an invalid limit" do
      get("/logs", params: { "limit" => "0" }, headers: session_headers)
      assert_response(:bad_request)

      get("/logs", params: { "limit" => "201" }, headers: session_headers)
      assert_response(:bad_request)

      get("/logs", params: { "limit" => "abc" }, headers: session_headers)
      assert_response(:bad_request)

      get("/logs", params: { "limit" => "5abc" }, headers: session_headers)
      assert_response(:bad_request)
    end
  end
end
