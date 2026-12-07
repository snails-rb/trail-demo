# The browser-facing chat BFF conversation routes: list, create, and show.
# Session auth and the upstream response mapping live in BaseController; the
# message route has its own MessagesController.
#
# The public paths use `/v1/chat/conversations`; the upstream agent uses
# `/v1/conversations`. The BFF keeps the browser contract stable.
module Chat
  class ConversationsController < BaseController
    before_action :reject_cross_origin_write!, only: :create

    def index
      proxy_to_agent(QueryAgentClient.get("/v1/conversations"))
    end

    def create
      proxy_to_agent(QueryAgentClient.post("/v1/conversations", nil))
    end

    def show
      proxy_to_agent(QueryAgentClient.get("/v1/conversations/" + params["id"]))
    end
  end
end
