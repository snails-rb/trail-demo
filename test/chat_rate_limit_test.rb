# Chat abuse limits at the dispatcher boundary — the core evaluates
# the declared rules before the controller (and its session auth)
# runs, so excess attempts are answered 429 even without a session.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class ChatRateLimitTest < Snails::Harness::IntegrationTest
    # Message sends are throttled per client address (default 10/min):
    # the first ten pass the dispatcher (then fail session auth), the
    # eleventh is answered 429 with the BFF error shape and Retry-After.
    test "message sends are throttled per client address" do
      10.times do
        post "/v1/chat/conversations/c_1234abcd/messages",
          params: { "content" => "hello" },
          as: :json,
          headers: { "X-Forwarded-For" => "203.0.113.61" }
        assert_not_equal 429, @response.status
      end

      post "/v1/chat/conversations/c_1234abcd/messages",
        params: { "content" => "hello" },
        as: :json,
        headers: { "X-Forwarded-For" => "203.0.113.61" }

      assert_response :too_many_requests
      assert_not_nil @response.headers["retry-after"]
      assert_equal "too many requests", @response.parsed_body["error"]
    end

    # Conversation creation has its own per-address bucket: exhausting
    # it does not throttle message sends from the same address.
    test "conversation creation is throttled separately from messages" do
      10.times do
        post "/v1/chat/conversations",
          params: {},
          as: :json,
          headers: { "X-Forwarded-For" => "203.0.113.62" }
        assert_not_equal 429, @response.status
      end

      post "/v1/chat/conversations",
        params: {},
        as: :json,
        headers: { "X-Forwarded-For" => "203.0.113.62" }
      assert_response :too_many_requests

      post "/v1/chat/conversations/c_1234abcd/messages",
        params: { "content" => "hello" },
        as: :json,
        headers: { "X-Forwarded-For" => "203.0.113.62" }
      assert_not_equal 429, @response.status
    end
  end
end
