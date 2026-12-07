# The chat BFF's upstream client. It calls the private query agent's internal
# conversation API. The browser never sees this client's address or token. The
# client returns an HttpResult; the BFF decides how to map it.
#
# The agent is a separate service; a slow or dead agent must not hold the
# browser request open, so the timeouts stay short.
class QueryAgentClient
  def self.get(path)
    return failure("query agent is not configured") unless configured?

    client.get(path)
  end

  def self.post(path, body)
    return failure("query agent is not configured") unless configured?

    client.post(path, body)
  end

  def self.client
    HttpClient.new(
      base_url: Snails.app.query_agent_url,
      token: Snails.app.query_agent_operator_token,
      open_timeout_seconds: Snails.app.query_agent_open_timeout_seconds,
      read_timeout_seconds: Snails.app.query_agent_read_timeout_seconds,
      span_name: "query_agent.request",
      failure_status: 502,
      timeout_status: 504,
      timeout_message: "query agent timed out",
      failure_message: "query agent is unavailable"
    )
  end

  def self.configured?
    !Snails.app.query_agent_url.nil? && !Snails.app.query_agent_operator_token.nil?
  end

  # The caller's failure result. The body is empty; the browser only sees the
  # message. Addresses, tokens, and stacks stay out of the response.
  def self.failure(message)
    HttpResult.failure(status: 503, message: message)
  end

  private_class_method :client, :configured?, :failure
end
