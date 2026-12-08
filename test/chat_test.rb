# Chat BFF and mock agent contract. The mock agent runs in the app under
# MOCK_AGENT=1; the BFF calls it over the same HTTP boundary the live private
# agent uses. The chat trace carries the mock server span and the SQL span so
# the answer can link to the trace.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class ChatTest < Snails::Harness::IntegrationTest
    include SessionHelper

    def tables
      [ "log_records", "trace_spans", "snails_queue_jobs", "snails_queue_occurrences" ]
    end

    def seed_error_log(service:, request_id:, level: "error")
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
        [ 1, Time.now.utc.strftime("%Y-%m-%d %H:%M:%S.%6N"), service, "demo-1", 300,
          level, "request.failed", request_id, "checkout failed", fields, "chat-test", 1, 1 ]
      )
    end

    def create_conversation
      post("/v1/chat/conversations", headers: session_headers)
      assert_response(:created)
      id = @response.parsed_body["id"]
      assert_equal(true, id.is_a?(String) && id.start_with?("c_"))
      id
    end

    def send_question(id, message)
      post("/v1/chat/conversations/#{id}/messages", params: { message: message },
        headers: session_headers, as: :json)
      assert_response(:accepted)
    end

    def conversation(id)
      get("/v1/chat/conversations/#{id}", headers: session_headers)
      assert_response(:ok)
      @response.parsed_body
    end

    def assistant_message(body)
      messages = body["messages"].to_a
      messages.find { |message| message["role"] == "assistant" }
    end

    # The warm-up test waits for the driver's own row; the driver runs in the
    # app's worker after the trigger's 202 response.
    def wait_for_demo_traffic_log
      deadline = Time.now + 8
      logs = []
      while Time.now < deadline
        get("/logs", headers: session_headers)
        assert_response(:ok)
        logs = @response.parsed_body["logs"]
        return logs if logs.any? { |log| log["event"] == "demo.traffic" }
        sleep(0.5)
      end
      logs
    end

    # The create/list/show/message flow runs through the BFF and the mock. The
    # answer carries the SQL and the trace id the UI links to.
    test "answers a suggested question with SQL and a trace id" do
      seed_error_log(service: "demo-api", request_id: "err-1")
      seed_error_log(service: "demo-search", request_id: "err-2")

      id = create_conversation
      send_question(id, "Which service had the most errors in the last hour?")
      body = conversation(id)
      message = assistant_message(body)

      assert_equal("answered", message["status"])
      assert_equal(true, message["answer"].to_s.include?("demo-api"))
      assert_equal(true, message["evidence"].is_a?(Hash))
      assert_equal(true, message["evidence"]["sql"].is_a?(String))
      assert_equal(true, message["evidence"]["trace_id"].to_s.match?(/\A[0-9a-f]{32}\z/))
    end

    # A new demo database is empty until the operator runs the warm-up. One
    # driver cycle must leave a real log row that the first suggested question
    # can return without a seed.
    test "answers the first live question after one demo cycle" do
      post("/demo/traffic", headers: session_headers)
      assert_response(:accepted)

      logs = wait_for_demo_traffic_log
      assert_equal(true, logs.any? { |log| log["event"] == "demo.traffic" })

      id = create_conversation
      send_question(id, "What did the app do in the last 10 minutes?")
      body = conversation(id)
      message = assistant_message(body)

      assert_equal("answered", message["status"])
      assert_equal(true, message["answer"].to_s.include?("last 10 minutes"))
      assert_equal(true, message["evidence"]["sql"].to_s.include?("log_tail"))
    end

    # The BFF requires the demo session; the agent token is not a browser
    # credential.
    test "chat requires a demo session" do
      post("/v1/chat/conversations", headers: { "Origin" => UI_ORIGIN })
      assert_response(:unauthorized)

      get("/v1/chat/conversations", headers: { "Origin" => UI_ORIGIN })
      assert_response(:unauthorized)
    end

    # The mock agent is a server-to-server route; a missing or wrong bearer
    # token is 401 with the Bearer challenge.
    test "mock agent requires a bearer token" do
      get("/mock-agent/v1/conversations")
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])

      get("/mock-agent/v1/conversations", headers: {
        "Authorization" => "Bearer wrong-token"
      })
      assert_response(:unauthorized)
      assert_equal('Bearer realm="trail"', @response.headers["www-authenticate"])
    end

    # The route table rejects a malformed id before any filter or agent call;
    # the request needs no session to get the 404.
    test "rejects an invalid conversation id" do
      get("/v1/chat/conversations/not-a-conversation")
      assert_response(:not_found)

      post("/v1/chat/conversations/not-a-conversation/messages", params: { message: "hi" }, as: :json)
      assert_response(:not_found)
    end

    # A message POST must be JSON; the agent receives the raw body.
    test "rejects a non-JSON message body" do
      id = create_conversation
      post("/v1/chat/conversations/#{id}/messages", params: { message: "hi" },
        headers: session_headers.merge("Content-Type" => "text/plain"))
      assert_response(:unsupported_media_type)
    end

    # The message is one required scalar String. A missing, blank, or
    # collection value is refused at the params boundary, before the mock
    # agent runs.
    test "rejects a missing or non-scalar message" do
      id = create_conversation

      post("/v1/chat/conversations/#{id}/messages", params: {}, headers: session_headers, as: :json)
      assert_response(:bad_request)
      assert_equal("bad_request", @response.parsed_body["error"])

      post("/v1/chat/conversations/#{id}/messages", params: { message: "" },
        headers: session_headers, as: :json)
      assert_response(:bad_request)
      assert_equal("bad_request", @response.parsed_body["error"])

      post("/v1/chat/conversations/#{id}/messages", params: { message: [ "hi" ] },
        headers: session_headers, as: :json)
      assert_response(:bad_request)
      assert_equal("bad_request", @response.parsed_body["error"])
    end

    # State-changing chat requests keep the Origin guard.
    test "rejects a disallowed origin" do
      post("/v1/chat/conversations", headers: {
        "Cookie" => session_cookie,
        "Origin" => "https://evil.example"
      })
      assert_response(:forbidden)
    end

    # Repeated message sends from one address stop at the per-IP limit:
    # the sends under the limit are accepted, the next one is 429 with the
    # standard error body, and it never reaches the agent. The case sends
    # its own X-Forwarded-For address so its bucket stays independent of
    # the other cases, which share the loopback peer.
    test "stops repeated message sends at the per-IP limit" do
      headers = session_headers("X-Forwarded-For" => "198.51.100.10")
      post("/v1/chat/conversations", headers: headers)
      assert_response(:created)
      id = @response.parsed_body["id"]

      10.times do
        post("/v1/chat/conversations/#{id}/messages", params: { message: "hi" },
          headers: headers, as: :json)
        assert_response(:accepted)
      end

      post("/v1/chat/conversations/#{id}/messages", params: { message: "hi" },
        headers: headers, as: :json)
      assert_response(:too_many_requests)
      assert_equal("too many requests", @response.parsed_body["error"])
    end

    # Conversation creation has its own per-IP bucket: creations under the
    # limit are accepted, the next one is 429 with the same error body.
    test "stops repeated conversation creation at the per-IP limit" do
      headers = session_headers("X-Forwarded-For" => "198.51.100.11")
      10.times do
        post("/v1/chat/conversations", headers: headers)
        assert_response(:created)
      end

      post("/v1/chat/conversations", headers: headers)
      assert_response(:too_many_requests)
      assert_equal("too many requests", @response.parsed_body["error"])
    end

  end
end
