# The single bearer token Trail accepts. A public demo has one shared token,
# not per-account tokens; the test harness uses a fixed test-only value so the
# live-server cases can exercise the auth path without an environment secret.
module IngestToken
  TEST_TOKEN = "trail-demo-test-token"

  # The token the current process accepts. A nil value closes ingest: the
  # controller answers 401 for every request instead of falling open.
  def self.current
    configured = Snails.app.ingest_token
    return configured unless configured.nil?

    Snails.env.test? ? TEST_TOKEN : nil
  end
end
