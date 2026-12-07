# The shared dev/test mock agent base. The enabled check and token auth are
# registered here so every mock controller inherits them.
#
# The mock runs only when MOCK_AGENT=1 and the process is not production; the
# routes answer 404 otherwise. It uses the same operator token the BFF sends to
# the real agent.
module MockAgent
  class BaseController < ApplicationController
    before_action :ensure_mock_agent_enabled!
    before_action :authenticate_mock_agent!

    private

    def ensure_mock_agent_enabled!
      if !MockAgentService.enabled?
        head(:not_found)
      end
    end

    # The mock uses the same operator token the BFF sends to the real agent.
    # An unconfigured token closes the mock instead of opening it.
    def authenticate_mock_agent!
      reject_unauthorized unless bearer_token_matches?(Snails.app.query_agent_operator_token)
    end
  end
end
