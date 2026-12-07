# The route table only — controllers load through gen/controllers.rb.
#
# The verb helpers (get/post/put/delete) and `resources` come from core
# (snails-core/snails/route_dsl.rb), which boot requires before this file. The
# table is built on the first dispatch, after boot has loaded the controllers,
# so the constants it names are already initialized.
module Snails
  module RouteTable
    # The upstream agent's conversation id format. Every route that carries an
    # id declares it, so a malformed id is a route miss and never reaches a
    # controller or the agent.
    CONVERSATION_ID_FORMAT = /c_[0-9a-f]{8,32}/

    def self.table
      [
        # The name avoids the core's Snails::HealthController.
        get("/up", DemoHealthController, :show),
        post("/v1/traces", Ingest::TracesController, :create),
        # The private query agent sends generated SQL here; it is not a public
        # browser route.
        post("/internal/queries", Internal::QueriesController, :create),
        *resource("/v1/session", SessionsController, :json, [ :show, :create, :destroy ]),
        *resources("/v1/chat/conversations", Chat::ConversationsController, :json, [ :index, :create, :show ],
          constraints: { id: CONVERSATION_ID_FORMAT }),
        post("/v1/chat/conversations/:id/messages", Chat::MessagesController, :create,
          as: :chat_message, constraints: { id: CONVERSATION_ID_FORMAT }),
        # Dev/test mock agent. The routes answer 404 unless MOCK_AGENT=1 and the
        # process is not production. The live demo uses the private agent.
        # Its collection/base name keeps the mock helpers distinct from the
        # browser-facing conversation helpers.
        *resources("/mock-agent/v1/conversations", MockAgent::ConversationsController, nil, [ :index, :create, :show ],
          as: :mock_agent_conversations, constraints: { id: CONVERSATION_ID_FORMAT }),
        post("/mock-agent/v1/conversations/:id/messages", MockAgent::MessagesController, :create,
          as: :mock_agent_message, constraints: { id: CONVERSATION_ID_FORMAT }),
        *resources("/traces", TracesController, :json, [ :index, :create, :show ]),
        get("/logs", LogsController, :index),
        # GET /demo/work is the driver's loopback workload. It is not a browser
        # route; the controller checks the operator token and X-Forwarded-* headers.
        get("/demo/work", DemoWorkController, :show),
        post("/demo/traffic", DemoTrafficController, :create)
      ]
    end
  end
end
