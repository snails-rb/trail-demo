# Session — issue a JWT cookie for the shared demo account, report its status,
# and clear it. There is no login page: the UI sends the public demo operator
# token to create, and the server verifies it against TRAIL_OPERATOR_TOKEN.
# The session has no server-side state; the signed cookie is the whole session.
#
class SessionsController < ApplicationController
  include JsonRequestGuard
  include SessionAuth

  before_action :reject_cross_origin_write!, only: [ :create, :destroy ]
  before_action :require_json_request!, only: :create

  # POST /v1/session — verify the public demo operator token and issue a JWT
  # cookie for the default demo account.
  def create
    if !session_configured?
      reject_request("session is not configured", :service_unavailable)
      return
    end
    expected = OperatorToken.current
    if expected.nil?
      reject_request("operator token is not configured", :service_unavailable)
      return
    end
    # A missing, blank, or non-string token is not a credential; it fails the
    # comparison and answers 401 like any other wrong token.
    provided = params["operator_token"]
    if !provided.present? ||
       !Snails::Security.secure_compare(provided.to_s, expected)
      reject_request("unauthorized", :unauthorized)
      return
    end

    ttl = Snails.app.session_ttl_seconds
    expires_at = Time.now.to_i + ttl
    token = SessionToken.encode("demo", expires_at)
    cookies[SessionAuth.cookie_name] = {
      value: token,
      httponly: true,
      secure: SessionAuth.secure_cookie?,
      same_site: SessionAuth.same_site,
      path: "/",
      max_age: ttl
    }
    render(json: { authenticated: true, expires_at: expires_at }, status: :created)
  end

  # GET /v1/session — whether the current cookie is signed and not expired.
  def show
    if !session_configured?
      reject_request("session is not configured", :service_unavailable)
      return
    end
    session = current_session
    if session.nil?
      render(json: { authenticated: false })
    else
      render(json: { authenticated: true, expires_at: session["exp"] })
    end
  end

  # DELETE /v1/session — clear the browser cookie. The JWT stays valid until
  # its expiry because the session has no server-side table.
  def destroy
    cookies.delete(SessionAuth.cookie_name, path: "/", secure: SessionAuth.secure_cookie?, httponly: true)
    head(:no_content)
  end
end
