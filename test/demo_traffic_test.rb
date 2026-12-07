# Demo driver contract: one POST /demo/traffic runs the app's own SQL and
# jobs, the normal/slow/error work lands in the log and trace streams, and
# /up reports the freshest stored rows. Cases run against a live server and
# inspect the same test database and trace capture.
require_relative "support/test_helper"
require "fileutils"

if Snails::Harness.file_selected?
  class DemoTrafficTest < Snails::Harness::IntegrationTest
    include SessionHelper

    CAPTURE_PATH = File.expand_path("../tmp/test-traces.jsonl", __dir__)
    GOLDEN = File.expand_path("fixtures/otlp_traces_golden.json", __dir__)

    def tables
      [ "log_records", "trace_spans", "snails_queue_jobs", "snails_queue_occurrences" ]
    end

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

    # Poll the capture file until the driver's jobs are present. The jobs run
    # in the app's worker after the driver log row is visible.
    def wait_for_capture
      deadline = Time.now + 8
      lines = []
      while Time.now < deadline
        lines = captured
        names = lines.map { |line| line["name"] }
        if names.include?("DemoTrafficJob process") &&
           names.include?("DemoSlowJob process") &&
           names.include?("DemoFailureJob process")
          return lines
        end
        sleep(0.2)
      end
      lines
    end

    # Poll the log API until the driver's normal, slow, and failed rows appear
    # or the deadline passes. The driver's jobs run in the app's worker; the
    # poll absorbs that queue delay.
    def wait_for_logs
      deadline = Time.now + 8
      while Time.now < deadline
        get("/logs", headers: session_headers)
        assert_response(:ok)
        logs = @response.parsed_body["logs"]
        if logs.any? { |log| log["event"] == "demo.traffic" } &&
           logs.any? { |log| log["event"] == "demo.slow" } &&
           logs.any? { |log| log["event"] == "job.failed" && log["fields"]["snails.job.name"] == "DemoFailureJob" }
          return logs
        end
        sleep(0.5)
      end
      logs
    end

    # The trigger enqueues the driver; the driver reads the app's own tables,
    # enqueues the count, slow, and failing jobs, and writes its own log.
    test "runs the demo traffic job and records its normal, slow, and failed work" do
      post("/demo/traffic", headers: session_headers)
      assert_response(:accepted)

      logs = wait_for_logs
      assert_equal(true, logs.is_a?(Array))
      assert_equal(
        true,
        logs.any? do |log|
          log["event"] == "request.completed" &&
            log["fields"]["url.path"] == "/demo/work" &&
            log["fields"]["http.response.status_code"] == 200
        end
      )
      assert_equal(
        true,
        logs.any? do |log|
          log["event"] == "request.failed" &&
            log["fields"]["url.path"] == "/demo/work" &&
            log["fields"]["http.response.status_code"] == 500
        end
      )
      lines = wait_for_capture
      assert_equal(true, lines.any? { |line| line["name"] == "DemoTrafficJob process" })
      assert_equal(true, lines.any? { |line| line["name"] == "DemoSlowJob process" })
      assert_equal(true, lines.any? { |line| line["name"] == "DemoFailureJob process" })
      assert_equal(
        true,
        lines.any? do |line|
          line["name"] == "GET /demo/work" &&
            line["attributes"]["http.response.status_code"] == 200
        end
      )
      assert_equal(
        true,
        lines.any? do |line|
          line["name"] == "GET /demo/work" &&
            line["attributes"]["http.response.status_code"] == 500
        end
      )
      assert_equal(
        true,
        lines.any? { |line| line["name"] == "SELECT \"trace_spans\"" }
      )
    end

    # The loopback workload uses the shared bearer parser, so a lowercase
    # scheme is accepted like the OTLP ingest path.
    test "accepts a lowercase bearer scheme on demo work" do
      get("/demo/work", params: { "mode" => "normal" }, headers: {
        "Authorization" => "bearer " + OperatorToken::TEST_TOKEN
      })
      assert_response(:ok)
      assert_equal("normal", @response.parsed_body["mode"])
    end

    # The loopback workload rejects a missing or wrong token with the Bearer
    # challenge.
    test "rejects a missing or wrong demo work token" do
      get("/demo/work", params: { "mode" => "normal" })
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])

      get("/demo/work", params: { "mode" => "normal" }, headers: {
        "Authorization" => "Bearer wrong-token"
      })
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])
    end

    # Any X-Forwarded-* header marks a proxied request; the loopback workload
    # answers 404 even when the caller carries the operator token.
    test "rejects every proxied demo work request" do
      headers = { "Authorization" => "Bearer " + OperatorToken::TEST_TOKEN }
      {
        "X-Forwarded-For" => "203.0.113.10",
        "X-Forwarded-Proto" => "https",
        "X-Forwarded-Host" => "trail-demo.example"
      }.each do |header, value|
        get("/demo/work", params: { "mode" => "normal" }, headers: headers.merge(header => value))
        assert_response(:not_found)
        assert_equal("not_found", @response.parsed_body["error"])
      end
    end

    # /up reports the newest stored log and trace; the trace list still serves
    # the stored trace. The driver's log supplies the log timestamp.
    test "serves the demo freshness on /up" do
      post("/demo/traffic", headers: session_headers)
      assert_response(:accepted)
      logs = wait_for_logs
      assert_equal(true, logs.is_a?(Array))

      TraceSpan.insert_rows!(OtlpTracesDecoder.new(golden).rows)
      get("/up")
      assert_response(:ok)
      body = @response.parsed_body
      assert_equal("ok", body["status"])
      assert_equal(true, body["demo"].is_a?(Hash))
      assert_equal(true, body["demo"]["latest_log_ts"].is_a?(String))
      assert_equal("1760000000123789000", body["demo"]["latest_trace_ts"])

      get("/traces", headers: session_headers)
      assert_response(:ok)
      assert_equal(1, @response.parsed_body["traces"].length)
    end

    # A client span in the test process sends trace_headers to the loopback
    # workload; the server span keeps the same trace id and its parent is the
    # client span.
    test "propagates the client trace to the loopback workload" do
      client = HttpClient.new(
        base_url: @base_url,
        token: OperatorToken::TEST_TOKEN,
        open_timeout_seconds: 2,
        read_timeout_seconds: 2,
        span_name: "test.client"
      )

      # The test process does not start the app's worker loop, so give its
      # tracer a capture transport and flush the client span by hand.
      previous_transport = Snails.tracer.transport
      previous_rate = Snails.tracer.sample_rate
      Snails::Tracer::Context.end_trace
      Snails.tracer.transport = TraceFileCapture.new(CAPTURE_PATH)
      Snails.tracer.sample_rate = 1.0

      result = nil
      begin
        result = client.get("/demo/work?mode=normal")
        assert_equal(false, result.failed?)
        assert_equal(200, result.status)
        Snails.tracer.flush
      ensure
        Snails.tracer.transport = previous_transport
        Snails.tracer.sample_rate = previous_rate
      end

      deadline = Time.now + 8
      client_line = nil
      server_line = nil
      while Time.now < deadline
        lines = captured
        client_line = lines.find { |line| line["name"] == "test.client" }
        if !client_line.nil?
          server_line = lines.find do |line|
            line["name"] == "GET /demo/work" &&
              line["parent_span_id"] == client_line["span_id"]
          end
        end
        break if !server_line.nil?
        sleep(0.2)
      end

      assert_equal(true, !client_line.nil?)
      assert_equal(true, !server_line.nil?)
      assert_equal(client_line["trace_id"], server_line["trace_id"])
      assert_equal(client_line["span_id"], server_line["parent_span_id"])
    end
  end
end
