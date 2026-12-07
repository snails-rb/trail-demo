# The shared API controller base. The framework's filter chain and response
# helpers live in ActionController::API; the app adds the rejection shape and
# the Origin check shared by session and state-changing trace requests.
class ApplicationController < ActionController::API
  private

  def reject_request(message, status)
    render(json: { error: message }, status: status)
  end

  # The 401 for a missing or wrong bearer token. RFC 9110 requires the
  # challenge header.
  def reject_unauthorized
    headers["WWW-Authenticate"] = 'Bearer realm="trail"'
    reject_request("unauthorized", :unauthorized)
  end

  # Compare the presented bearer token with the configured token. A missing
  # setting never matches, so the endpoint stays closed.
  def bearer_token_matches?(expected_token)
    return false if expected_token.nil?

    authenticate_with_http_token do |presented_token, _options|
      Snails::Security.secure_compare(presented_token, expected_token)
    end
  end

  # State-changing requests must come from an allowed browser origin. CORS
  # controls whether a response is readable; it does not stop the request.
  # SameSite and this check are the two CSRF guards.
  def reject_cross_origin_write!
    policy = Snails.cors
    if policy.nil? || !policy.origin_allowed?(request.headers["Origin"])
      reject_request("origin is not allowed", :forbidden)
    end
  end
end
