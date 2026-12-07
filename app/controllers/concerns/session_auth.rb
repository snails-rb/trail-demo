# Session auth — verify the JWT in the session cookie. Failure is 401 with no
# database read. A missing SECRET_KEY_BASE closes the session paths with 503,
# because the app can neither sign nor verify without the key.
#
# Controllers register the filter themselves; the concern only supplies the
# checks.
module SessionAuth
  PRODUCTION_COOKIE = "__Host-session"
  DEVELOPMENT_COOKIE = "trail-session"

  # The cookie name follows the transport. __Host- requires Secure and HTTPS;
  # local development uses plain HTTP, so it gets an unprefixed name.
  def self.cookie_name
    if Snails.env.development? || Snails.env.test?
      DEVELOPMENT_COOKIE
    else
      PRODUCTION_COOKIE
    end
  end

  def self.secure_cookie?
    cookie_name == PRODUCTION_COOKIE
  end

  def self.same_site
    secure_cookie? ? :strict : :lax
  end

  private

  def authenticate_session!
    if !session_configured?
      reject_request("session is not configured", :service_unavailable)
      return
    end
    if current_session.nil?
      reject_request("unauthorized", :unauthorized)
    end
  end

  def session_configured?
    !Snails.app.session_secret.nil?
  end

  def current_session
    token = cookies[SessionAuth.cookie_name]
    return nil if token.empty?

    begin
      SessionToken.decode(token)
    rescue SessionToken::DecodeError
      nil
    end
  end
end
