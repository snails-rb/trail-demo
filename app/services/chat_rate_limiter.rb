# Chat abuse control: fixed-window counters over the core's per-process
# cache, checked in the chat BFF before anything is proxied to the agent.
#
# The public demo account is shared by every visitor and its token ships
# in the UI bundle, so a session cannot distinguish callers; the client IP
# and the global caps are the keys that hold. Windows restart on process
# restart (the cache is per-process), which the single-process deployment
# accepts: only the operator can restart the app.
#
# Conversation creation and message sending carry separate per-IP buckets:
# creating a conversation never reaches the model, so it is bounded on its
# own, while the global hourly and daily caps count messages only — they
# are the quota circuit breaker for model calls.
class ChatRateLimiter
  # Whether this attempt is over any limit that applies to it. The
  # per-IP check runs first, so a caller over its own limit is rejected
  # without burning the global counters.
  #
  # @param kind [Symbol] :message for a chat message, :create for a new
  #   conversation
  # @param remote_ip [String, nil] the client address from the request
  # @return [Boolean] true when the attempt must be rejected
  def self.exceeded?(kind, remote_ip)
    ip = remote_ip.to_s
    ip = "unknown" if ip.empty?
    return true if ActionController::RateLimiter.exceeded?("chat/#{kind}/ip/#{ip}", 60, ip_limit_for(kind))
    return true if kind == :message && global_exceeded?

    false
  end

  # The per-IP limit for a kind, from app settings.
  #
  # @param kind [Symbol] :message or :create
  # @return [Integer] attempts allowed per minute from one address
  def self.ip_limit_for(kind)
    kind == :message ? Snails.app.chat_message_ip_limit : Snails.app.chat_create_ip_limit
  end

  # The global message caps: an hour window and a day window, each opened
  # by its first message. A caller trips whichever window fills first.
  #
  # @return [Boolean] true when either global window is over its cap
  def self.global_exceeded?
    return true if ActionController::RateLimiter.exceeded?("chat/global/hour", 3_600, Snails.app.chat_global_per_hour)

    ActionController::RateLimiter.exceeded?("chat/global/day", 86_400, Snails.app.chat_global_per_day)
  end

  private_class_method :ip_limit_for, :global_exceeded?
end
