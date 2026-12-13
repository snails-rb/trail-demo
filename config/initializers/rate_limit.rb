# Chat abuse limits — core (ActionDispatch::RateLimit) declarations.
# Per-IP limits key on the client address; the global caps count
# messages across all visitors under a constant key. Limit values
# come from app settings (see config/application.rb).

ActionDispatch::RateLimit.throttle("chat_create/ip", limit: Snails.app.chat_create_ip_limit, period: 60) do |req|
  req.remote_ip if req.post? && req.path == "/v1/chat/conversations"
end

ActionDispatch::RateLimit.throttle("chat_message/ip", limit: Snails.app.chat_message_ip_limit, period: 60) do |req|
  req.remote_ip if req.post? && req.path.start_with?("/v1/chat/conversations/") && req.path.end_with?("/messages")
end

ActionDispatch::RateLimit.throttle("chat/global/hour", limit: Snails.app.chat_global_per_hour, period: 3_600) do |req|
  "global" if req.post? && req.path.start_with?("/v1/chat/conversations/") && req.path.end_with?("/messages")
end

ActionDispatch::RateLimit.throttle("chat/global/day", limit: Snails.app.chat_global_per_day, period: 86_400) do |req|
  "global" if req.post? && req.path.start_with?("/v1/chat/conversations/") && req.path.end_with?("/messages")
end
