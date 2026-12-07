# The shared demo operator token. The UI sends it to POST /v1/session; the
# server compares it with TRAIL_OPERATOR_TOKEN. The token is intentionally
# public: it only starts the shared demo session and grants no data beyond the
# public demo. It is not the OTLP ingest token.
module OperatorToken
  TEST_TOKEN = "trail-demo-test-operator-token"

  # The token the current process accepts. A nil value closes session
  # creation instead of falling open.
  def self.current
    configured = Snails.app.operator_token
    return configured unless configured.nil?

    Snails.env.test? ? TEST_TOKEN : nil
  end
end
