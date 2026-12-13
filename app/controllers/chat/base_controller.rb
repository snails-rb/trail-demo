# The shared chat BFF base: session auth, demo session helpers, and the
# upstream response mapping. Session auth is registered here so every chat
# controller inherits it.
#
# The agent address and token stay on the server; the browser only sees the
# upstream result after proxy_to_agent maps it.
module Chat
  class BaseController < ApplicationController
    include SessionAuth

    before_action :authenticate_session!

    private

    # The upstream result becomes the browser response. A 401 or 403 from the
    # agent is an internal token problem, not an expired browser session; map
    # it to 502 so the UI does not sign the visitor out.
    def proxy_to_agent(result)
      if result.failed?
        render(json: { error: result.error }, status: result.status)
      elsif result.status == 401 || result.status == 403
        render(json: { error: "query agent rejected the internal token" }, status: :bad_gateway)
      else
        render(result.body, status: result.status, content_type: "application/json")
      end
    end
  end
end
