module Chat
  class ConversationsController < BaseController
    before_action :reject_cross_origin_write!, only: :create
    before_action :enforce_create_rate_limit!, only: :create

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
