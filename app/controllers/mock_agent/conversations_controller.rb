# The dev/test mock query agent's conversation HTTP surface: list, create,
# and show. The message route has its own MessagesController.
#
# The routes mirror the private agent contract. The mock runs the suggested SQL
# through the app's ReadOnlyQuery service, so the SQL execution trace is the
# same as the live path.
module MockAgent
  class ConversationsController < BaseController
    def index
      render(json: { conversations: MockAgentService.list })
    end

    def create
      conversation = MockAgentService.create_conversation
      render(json: {
        id: conversation["id"],
        created_at: conversation["created_at"]
      }, status: :created)
    end

    def show
      conversation = MockAgentService.find(params["id"])
      if conversation.nil?
        reject_request("not found", :not_found)
      else
        render(json: {
          id: conversation["id"],
          created_at: conversation["created_at"],
          messages: MockAgentService.messages(conversation)
        })
      end
    end
  end
end
