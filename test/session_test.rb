# Session contract — the public demo operator token creates a signed JWT
# cookie, the trace API requires that cookie, and tampered or expired tokens
# are rejected. There is no login page and no server-side session store.
ENV["SECRET_KEY_BASE"] = "test-secret-key-base"

require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class SessionTest < Snails::Harness::IntegrationTest
    ORIGIN = "http://127.0.0.1:5173"
    EVIL = "https://evil.example"
    OPERATOR_TOKEN = OperatorToken::TEST_TOKEN

    def tables
      [ "trace_spans" ]
    end

    def login(token = OPERATOR_TOKEN, origin = ORIGIN)
      post(
        "/v1/session",
        params: { "operator_token" => token },
        headers: { "Origin" => origin },
        as: :json
      )
    end

    def session_cookie_line
      @response.set_cookies.find do |value|
        value.start_with?(SessionAuth.cookie_name + "=")
      end
    end

    def session_cookie
      line = session_cookie_line
      return nil if line.nil?

      line.split(";").first
    end

    def session_headers(cookie)
      { "Cookie" => cookie, "Origin" => ORIGIN }
    end

    # A valid operator token returns 201 with an HttpOnly SameSite cookie. The
    # cookie is a JWT, and the operator token is absent from the response.
    test "login sets a session cookie without the operator token" do
      login
      assert_response(:created)
      line = session_cookie_line
      assert_not_nil(line)
      assert_equal(true, line.include?("HttpOnly"))
      assert_equal(false, line.include?("Secure"))
      assert_equal(true, line.include?("SameSite=Lax"))
      assert_equal(true, line.include?("Path=/"))
      assert_equal(true, line.include?("Max-Age="))
      assert_equal(false, line.include?(OPERATOR_TOKEN))
      assert_equal(false, @response.body.include?(OPERATOR_TOKEN))
      assert_equal(true, @response.parsed_body["authenticated"])
      assert_equal(3, session_cookie.split("=", 2)[1].split(".").length)
    end

    # A wrong token is 401 and sets no cookie.
    test "wrong operator token is unauthorized" do
      login("wrong-token")
      assert_response(:unauthorized)
      assert_equal(0, @response.set_cookies.length)
    end

    # A missing, blank, or non-string token is unauthorized, not a 500.
    test "login rejects missing, blank, or non-string tokens" do
      post("/v1/session", params: {}, headers: { "Origin" => ORIGIN }, as: :json)
      assert_response(:unauthorized)

      login(nil)
      assert_response(:unauthorized)
      login("")
      assert_response(:unauthorized)
      login(123)
      assert_response(:unauthorized)
      login(true)
      assert_response(:unauthorized)
      login([ OPERATOR_TOKEN ])
      assert_response(:unauthorized)
      login({ "value" => OPERATOR_TOKEN })
      assert_response(:unauthorized)
      assert_equal(0, @response.set_cookies.length)
    end

    # A write from a disallowed Origin is 403.
    test "login without an allowed origin is forbidden" do
      login(OPERATOR_TOKEN, EVIL)
      assert_response(:forbidden)
      assert_equal(0, @response.set_cookies.length)
    end

    # A non-JSON body is 415.
    test "login rejects a non-json body" do
      post("/v1/session", params: { "operator_token" => OPERATOR_TOKEN },
        headers: { "Origin" => ORIGIN })
      assert_response(:unsupported_media_type)
    end

    # A missing cookie reports unauthenticated.
    test "session status without a cookie is unauthenticated" do
      get("/v1/session", headers: { "Origin" => ORIGIN })
      assert_response(:ok)
      assert_equal(false, @response.parsed_body["authenticated"])
    end

    # A valid cookie reports authenticated with an expiry.
    test "session status with a valid cookie is authenticated" do
      login
      get("/v1/session", headers: { "Cookie" => session_cookie })
      assert_response(:ok)
      assert_equal(true, @response.parsed_body["authenticated"])
      assert_equal(true, @response.parsed_body["expires_at"].is_a?(Integer))
    end

    # A tampered cookie is unauthenticated.
    test "tampered cookie is not authenticated" do
      login
      tampered = session_cookie + "x"
      get("/v1/session", headers: { "Cookie" => tampered })
      assert_response(:ok)
      assert_equal(false, @response.parsed_body["authenticated"])
    end

    # An expired JWT is unauthenticated; expiry is the revocation ceiling.
    test "expired token is not authenticated" do
      expired = SessionToken.encode("demo", Time.now.to_i - 60)
      get("/v1/session", headers: { "Cookie" => SessionAuth.cookie_name + "=" + expired })
      assert_response(:ok)
      assert_equal(false, @response.parsed_body["authenticated"])
    end

    # Logout is a state change; a disallowed Origin is 403.
    test "logout without an allowed origin is forbidden" do
      login
      delete("/v1/session", headers: { "Cookie" => session_cookie, "Origin" => EVIL })
      assert_response(:forbidden)
    end

    # Logout clears the cookie with Max-Age=0.
    test "logout clears the cookie" do
      login
      delete("/v1/session", headers: session_headers(session_cookie))
      assert_response(:no_content)
      cleared = session_cookie_line
      assert_not_nil(cleared)
      assert_equal(true, cleared.include?("Max-Age=0"))
    end

    # The trace API requires a session.
    test "trace API requires a session" do
      login
      cookie = session_cookie
      get("/traces")
      assert_response(:unauthorized)

      get("/traces", headers: { "Cookie" => cookie })
      assert_response(:ok)
      assert_equal(0, @response.parsed_body["traces"].length)
    end

    # A tampered session is rejected by the trace API.
    test "trace API rejects a tampered session" do
      login
      get("/traces", headers: { "Cookie" => session_cookie + "x" })
      assert_response(:unauthorized)
    end

    # The workload requires a session.
    test "workload requires a session" do
      login
      cookie = session_cookie
      post("/traces")
      assert_response(:unauthorized)

      post("/traces", headers: { "Cookie" => cookie, "Origin" => ORIGIN })
      assert_response(:accepted)
      assert_equal("queued", @response.parsed_body["job"])
    end
  end
end
