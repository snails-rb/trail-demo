# The dev/test mock query agent's message route. The mock answers the message
# immediately through MockAgentService, so local development and Playwright run
# the browser flow without the private agent service.
module MockAgent
  class MessagesController < BaseController
    include JsonRequestGuard

    before_action :require_json_request!

    def create
      message = params.expect(:message)
      # params.expect rejects missing, blank, and shaped values today. The
      # String check keeps a typed JSON body from reaching the mock as a number
      # once core preserves JSON scalar types.
      if !message.is_a?(String)
        reject_request("message must be a String", :bad_request)
        return
      end

      turn = MockAgentService.add_message(params["id"], message)
      if turn.nil?
        reject_request("not found", :not_found)
      else
        render(json: {
          message_id: turn["message_id"],
          status: turn["status"],
          poll_after_ms: 1_000
        }, status: :accepted)
      end
    end
  end
end
