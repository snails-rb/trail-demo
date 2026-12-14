# The demo driver's loopback workload. The driver calls this route over HTTP
# so each cycle produces a real request log and a request trace. The route is
# not a browser route: it requires the demo operator token and rejects any
# request that came through the public proxy.
class DemoWorkController < ApplicationController
  include ProxiedRequestGuard

  SLOW_SECONDS = 1.2

  before_action :reject_proxied_request!
  before_action :authenticate_demo_work!

  # GET /demo/work?mode=normal|slow|error — one real app request.
  def show
    mode = params["mode"]
    case mode
    when "normal"
      render_normal
    when "slow"
      sleep(SLOW_SECONDS)
      render(json: { mode: "slow" })
    when "error"
      reject_request("demo error", :internal_server_error)
    else
      reject_request("mode must be normal, slow, or error", :bad_request)
    end
  end

  private

  def render_normal
    spans = TraceSpan.count_stored_since(2.minutes.ago)
    render(json: { mode: "normal", spans: spans })
  end

  # The demo operator token is public, but this route stays loopback-only.
  # The token check keeps a same-host caller without the token out.
  def authenticate_demo_work!
    reject_unauthorized unless bearer_token_matches?(OperatorToken.current)
  end
end
