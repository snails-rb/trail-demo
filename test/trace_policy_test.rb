require_relative "support/test_helper"

# The queue-table policy reads the table from db.query.summary. Raw SQL no
# longer carries db.collection.name, so a queue span would reach the demo UI
# if the policy kept reading the old attribute.
if Snails::Harness.file_selected?
  class TracePolicyTest < Snails::Harness::IntegrationTest
    TRACE_ID = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    ROOT_SPAN_ID = "bbbbbbbbbbbbbbbb"
    CHILD_SPAN_ID = "cccccccccccccccc"

    def span(summary, span_id, parent_span_id = nil)
      Snails::Tracer::Span.new(
        name: summary,
        trace_id: TRACE_ID,
        span_id: span_id,
        parent_span_id: parent_span_id,
        kind: :client,
        start_time: Time.now.utc,
        attributes: { "db.query.summary" => summary }
      )
    end

    def request_span(route, status, span_id, method: "GET", controller: nil, action: nil)
      attributes = {
        "http.request.method" => method,
        "http.response.status_code" => status
      }
      attributes["http.route"] = route unless route.nil?
      attributes["snails.controller"] = controller unless controller.nil?
      attributes["snails.action"] = action unless action.nil?
      name = route.nil? ? method : method + " " + route
      Snails::Tracer::Span.new(
        name: name,
        trace_id: TRACE_ID,
        span_id: span_id,
        parent_span_id: nil,
        kind: :server,
        start_time: Time.now.utc,
        attributes: attributes
      )
    end

    def job_span(job_name, span_id)
      Snails::Tracer::Span.new(
        name: job_name + " process",
        trace_id: TRACE_ID,
        span_id: span_id,
        parent_span_id: nil,
        kind: :consumer,
        start_time: Time.now.utc,
        attributes: { "snails.job.name" => job_name }
      )
    end

    def trace(*spans)
      result = Snails::Tracer::Trace.new(TRACE_ID)
      spans.each { |span| result.add(span) }
      result
    end

    def policy
      TrailTracePolicy.new
    end

    # A queue table span is internal and dropped before delivery.
    test "drops a queue table database span" do
      assert_equal(false, policy.keep_span?(span("UPDATE \"snails_queue_jobs\"", ROOT_SPAN_ID)))
    end

    # A queue child is dropped while the trace's own database span stays.
    test "drops a queue child and keeps the trace database span" do
      root = span("SELECT trace_spans", ROOT_SPAN_ID)
      child = span("SELECT \"snails_queue_jobs\"", CHILD_SPAN_ID, ROOT_SPAN_ID)
      assert_equal(true, policy.keep_span?(root))
      assert_equal(false, policy.keep_span?(child))
    end

    # A normal trace-table span is not internal.
    test "keeps a trace table database span" do
      assert_equal(true, policy.keep_span?(span("SELECT trace_spans", ROOT_SPAN_ID)))
    end

    # The log sink writes log_records on every batch; those DB spans are
    # internal, not demo trace data.
    test "drops a log_records database span" do
      assert_equal(false, policy.keep_span?(span("INSERT INTO log_records", ROOT_SPAN_ID)))
    end

    # The log reader is an internal request; its own trace must not reach the
    # demo list.
    test "drops the log reader request trace" do
      request = request_span("/logs", 200, ROOT_SPAN_ID, controller: "LogsController", action: "index")
      assert_equal(false, policy.keep_trace?(trace(request)))
    end

    # Chat polling and conversation creation are UI reads; the question
    # itself is the demo's work and keeps its trace.
    test "drops the chat polling trace" do
      request = request_span(
        "/v1/chat/conversations/:id",
        200,
        ROOT_SPAN_ID,
        controller: "Chat::ConversationsController",
        action: "show"
      )
      assert_equal(false, policy.keep_trace?(trace(request)))
    end

    # The chat message is the demo's question path; it keeps its trace.
    test "keeps the chat message trace" do
      request = request_span(
        "/v1/chat/conversations/:id/messages",
        202,
        ROOT_SPAN_ID,
        method: "POST",
        controller: "Chat::MessagesController",
        action: "create"
      )
      assert_equal(true, policy.keep_trace?(trace(request)))
    end

    # The mock agent's message route is the same question path in dev/test.
    test "keeps the mock agent message trace" do
      request = request_span(
        "/mock-agent/v1/conversations/:id/messages",
        202,
        ROOT_SPAN_ID,
        method: "POST",
        controller: "MockAgent::MessagesController",
        action: "create"
      )
      assert_equal(true, policy.keep_trace?(trace(request)))
    end

    # The trace delivery job runs every second; its own job trace is internal.
    test "drops the trace delivery job trace" do
      assert_equal(false, policy.keep_trace?(trace(job_span("Snails::TraceDeliveryJob", ROOT_SPAN_ID))))
    end

    # The demo workload job is app work and keeps its trace.
    test "keeps the demo workload job trace" do
      assert_equal(true, policy.keep_trace?(trace(job_span("CountTraceSpansJob", ROOT_SPAN_ID))))
    end

    # A route miss has no http.route and a 404 status; it is bot noise.
    test "drops a route-miss 404 trace" do
      assert_equal(false, policy.keep_trace?(trace(request_span(nil, 404, ROOT_SPAN_ID))))
    end

    # A matched route that answers 404 is trace data, not a route miss.
    test "keeps a matched 404 trace" do
      request = request_span(
        "/widgets/:id",
        404,
        ROOT_SPAN_ID,
        controller: "WidgetsController",
        action: "show"
      )
      assert_equal(true, policy.keep_trace?(trace(request)))
      assert_equal("GET /widgets/:id", request.name)
    end

    # A batch can hold only children; the rootless fragment stays because its
    # root arrived in another batch.
    test "keeps a trace fragment without a root" do
      child = span("SELECT trace_spans", CHILD_SPAN_ID, ROOT_SPAN_ID)
      assert_equal(true, policy.keep_trace?(trace(child)))
    end
  end
end
