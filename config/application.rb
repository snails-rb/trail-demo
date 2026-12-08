# App settings — one reader per setting, read through `Snails.app.<name>`.
#
# The name states the contract:
#   name             optional or defaulted; nil means "not configured"
#   name!            required; raises when missing
#   name?            boolean feature flag
#   name_configured? an optional pair is present as a whole
#
# Read ENV here, convert to the type the app uses, and keep the default in
# the method. App code reads `Snails.app` for its settings, never `ENV`.
# Environment-dependent wiring (time zone, queue adapter, mailer, boot
# settings) lives in config/environment.rb.
module Snails
  class Application
    def app_name
      "trail-demo"
    end

    # Optional: an empty value closes the session paths with 503, so the demo
    # can run without sessions.
    def session_secret
      value = ENV.fetch("SECRET_KEY_BASE", "")
      value.empty? ? nil : value
    end

    def session_secret!
      session_secret || raise(ArgumentError, "SECRET_KEY_BASE is missing")
    end

    def session_ttl_seconds
      positive_integer("SESSION_TTL_SECONDS", 7 * 24 * 60 * 60)
    end

    # The query agent is an optional pair: both values must be present, or
    # neither. Development and test derive the mock agent's pair.
    def query_agent_url
      value = ENV.fetch("QUERY_AGENT_URL", "")
      return value.delete_suffix("/") unless value.empty?
      return nil unless mock_agent?
      "http://127.0.0.1:" + ENV.fetch("PORT", "3000") + "/mock-agent"
    end

    def query_agent_operator_token
      value = ENV.fetch("QUERY_AGENT_OPERATOR_TOKEN", "")
      return value unless value.empty?
      mock_agent? ? "trail-demo-mock-agent-token" : nil
    end

    def query_agent_open_timeout_seconds
      positive_integer("QUERY_AGENT_OPEN_TIMEOUT_S", 2)
    end

    def query_agent_read_timeout_seconds
      positive_integer("QUERY_AGENT_READ_TIMEOUT_S", 5)
    end

    # Chat abuse limits: fixed windows over ChatRateLimiter's counters.
    # The per-IP limits count attempts per minute; the global limits count
    # messages per hour and per day across all visitors.
    def chat_message_ip_limit
      positive_integer("TRAIL_CHAT_MESSAGE_IP_LIMIT", 10)
    end

    def chat_create_ip_limit
      positive_integer("TRAIL_CHAT_CREATE_IP_LIMIT", 10)
    end

    def chat_global_per_hour
      positive_integer("TRAIL_CHAT_GLOBAL_PER_HOUR", 60)
    end

    def chat_global_per_day
      positive_integer("TRAIL_CHAT_GLOBAL_PER_DAY", 1_000)
    end

    # The in-app mock is on by default in development and test; production
    # never enables it.
    def mock_agent?
      return false if Snails.env.production?
      value = ENV.fetch("MOCK_AGENT", "")
      return Snails.env.development? || Snails.env.test? if value.empty?
      value == "1"
    end

    # The raw flag is reported by /up; the predicate decides whether the
    # recurring driver runs.
    def demo_driver
      value = ENV.fetch("DEMO_DRIVER", "1")
      value.empty? ? "1" : value
    end

    def demo_driver?
      return false if Snails.env.test?
      demo_driver == "1"
    end

    def demo_work_url
      value = ENV.fetch("DEMO_WORK_URL", "")
      return value.delete_suffix("/") unless value.empty?
      "http://127.0.0.1:" + ENV.fetch("PORT", "3000")
    end

    def demo_work_open_timeout_seconds
      positive_integer("DEMO_WORK_OPEN_TIMEOUT_S", 1)
    end

    def demo_work_read_timeout_seconds
      positive_integer("DEMO_WORK_READ_TIMEOUT_S", 4)
    end

    # Exact browser origins; the policy rejects "*".
    def cors_origins
      raw = ENV.fetch("TRAIL_CORS_ORIGINS", "http://127.0.0.1:5173,http://localhost:5173")
      raw.split(",").map { |origin| origin.strip }.reject { |origin| origin.empty? }
    end

    def log_host_name
      ENV.fetch("HOST_NAME", "trail-demo")
    end

    # Trace export is an optional pair: both values or neither.
    def trail_otlp_endpoint
      value = ENV.fetch("TRAIL_OTLP_ENDPOINT", "")
      value.empty? ? nil : value
    end

    def trail_otlp_configured?
      !trail_otlp_endpoint.nil? && !ingest_token.nil?
    end

    def trail_sample_rate
      raw = ENV.fetch("TRAIL_SAMPLE_RATE", "")
      return 1.0 if raw.empty?

      begin
        value = Float(raw)
      rescue ArgumentError
        raise ArgumentError, "TRAIL_SAMPLE_RATE must be a number between 0.0 and 1.0"
      end
      if value < 0.0 || value > 1.0
        raise ArgumentError, "TRAIL_SAMPLE_RATE must be between 0.0 and 1.0"
      end
      value
    end

    # Optional feature gates: an absent token closes the endpoint instead of
    # opening it.
    def ingest_token
      value = ENV.fetch("TRAIL_INGEST_TOKEN", "")
      value.empty? ? nil : value
    end

    def ingest_token!
      ingest_token || raise(ArgumentError, "TRAIL_INGEST_TOKEN is missing")
    end

    def operator_token
      value = ENV.fetch("TRAIL_OPERATOR_TOKEN", "")
      value.empty? ? nil : value
    end

    def internal_sql_token
      value = ENV.fetch("TRAIL_INTERNAL_SQL_TOKEN", "")
      value.empty? ? nil : value
    end

    def ingest_loopback_only?
      ENV.fetch("TRAIL_INGEST_LOOPBACK_ONLY", "") == "1"
    end

    # App-owned startup check. Snails never calls this method; this app calls
    # it from its own boot path. Only the session TTL is checked: every other
    # setting has a safe default or degrades when it is absent.
    def validate_settings!
      session_ttl_seconds
    end

    private

    def positive_integer(name, default)
      raw = ENV.fetch(name, "")
      return default if raw.empty?
      value = Integer(raw)
      raise ArgumentError, "#{name} must be a positive integer" if value <= 0
      value
    rescue ArgumentError
      raise ArgumentError, "#{name} must be a positive integer"
    end
  end
end
