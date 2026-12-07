# The demo driver's HTTP client. It calls the app's own loopback workload
# route so every cycle leaves real request logs, not only job events. The
# server request becomes a trace with method, path, status, and duration.
#
# The route is loopback-only and accepts the public demo operator token. The
# token only starts demo work; the request never leaves the host.
class DemoWorkClient
  MODES = %w[normal slow error].freeze

  def self.get(mode)
    if !MODES.include?(mode)
      raise ArgumentError, "demo work mode must be normal, slow, or error"
    end

    token = OperatorToken.current
    if token.nil?
      return HttpResult.failure(status: 0, message: "operator token is not configured")
    end

    HttpClient.new(
      base_url: Snails.app.demo_work_url,
      token: token,
      open_timeout_seconds: Snails.app.demo_work_open_timeout_seconds,
      read_timeout_seconds: Snails.app.demo_work_read_timeout_seconds,
      span_name: "demo.work",
      span_attributes: { "demo.work.mode" => mode },
      failure_status: 0,
      timeout_status: 0,
      timeout_message: "demo work timed out",
      failure_message: "demo work is unavailable"
    ).get(RouteHelpers.demo_work_path + "?mode=" + mode)
  end
end
