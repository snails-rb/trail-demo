# Session helpers for the live-server cases. The demo has no login page; the
# test sends the public demo operator token and keeps the cookie it gets.
module SessionHelper
  UI_ORIGIN = "http://127.0.0.1:5173"
  NEXT_CLIENT_IP = [ 0 ]

  # The `name=value` pair of the session cookie, created for this test case.
  def session_cookie
    return @session_cookie if defined?(@session_cookie)

    post(
      "/v1/session",
      params: { "operator_token" => OperatorToken::TEST_TOKEN },
      headers: { "Content-Type" => "application/json", "Origin" => UI_ORIGIN },
      as: :json
    )
    assert_response(:created)
    line = @response.set_cookies.find do |cookie|
      cookie.start_with?(SessionAuth.cookie_name + "=")
    end
    if line.nil?
      raise "session cookie missing from #{@response.set_cookies.inspect}"
    end
    @session_cookie = line.split(";").first
  end

  def session_headers(extra = {})
    { "Cookie" => session_cookie, "Origin" => UI_ORIGIN, "X-Forwarded-For" => client_ip }.merge(extra)
  end

  # Per-case client address for rate-limit isolation: every case
  # shares one harness peer address, and the server cache is not
  # cleared between cases, so each case gets its own address.
  def client_ip
    return @client_ip if defined?(@client_ip)

    NEXT_CLIENT_IP[0] += 1
    @client_ip = "203.0.113.#{NEXT_CLIENT_IP[0]}"
  end
end
