# Session helpers for the live-server cases. The demo has no login page; the
# test sends the public demo operator token and keeps the cookie it gets.
module SessionHelper
  UI_ORIGIN = "http://127.0.0.1:5173"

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
    { "Cookie" => session_cookie, "Origin" => UI_ORIGIN }.merge(extra)
  end
end
