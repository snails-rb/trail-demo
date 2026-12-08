# The browser-facing chat BFF message route. A message belongs to one
# conversation, so the route is a nested collection and this controller is
# separate from ConversationsController.
#
# The request body is forwarded unchanged to the private query agent; the
# agent or the in-app mock owns message validation.
module Chat
  class MessagesController < BaseController
    include JsonRequestGuard

    before_action :reject_cross_origin_write!
    before_action :require_json_request!
    before_action :enforce_message_rate_limit!

    def create
      proxy_to_agent(
        QueryAgentClient.post(
          "/v1/conversations/" + params["id"] + "/messages",
          request.raw_post
        )
      )
    end
  end
end
