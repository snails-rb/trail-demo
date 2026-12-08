# Loads every service under app/services/ — plain classes for domain operations.
# >>> snails generate
# scan: services/**/*
require_relative "../app/services/chat_rate_limiter"
require_relative "../app/services/demo_work_client"
require_relative "../app/services/internal_log_filter"
require_relative "../app/services/internal_operations"
require_relative "../app/services/log_record_batch"
require_relative "../app/services/log_record_transport"
require_relative "../app/services/mock_agent_service"
require_relative "../app/services/otlp_traces_decoder"
require_relative "../app/services/query_agent_client"
require_relative "../app/services/read_only_query"
require_relative "../app/services/trace_search"
require_relative "../app/services/trail_trace_policy"
# <<< snails generate
