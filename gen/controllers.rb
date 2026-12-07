# Loads app/controllers/concerns/ and then every controller under app/controllers/.
#
# The only controller load edge — config/routes.rb declares the route table and
# nothing else. Scan order is load order; `controllers/**/*` recurses.
# >>> snails generate
# scan: controllers/concerns/**
# scan: controllers/**/*
require_relative "../app/controllers/concerns/bearer_auth"
require_relative "../app/controllers/concerns/ingest_rejection"
require_relative "../app/controllers/concerns/internal_sql_token_auth"
require_relative "../app/controllers/concerns/json_request_guard"
require_relative "../app/controllers/concerns/otlp_request_body"
require_relative "../app/controllers/concerns/proxied_request_guard"
require_relative "../app/controllers/concerns/session_auth"
require_relative "../app/controllers/application_controller"
require_relative "../app/controllers/chat/base_controller"
require_relative "../app/controllers/chat/conversations_controller"
require_relative "../app/controllers/chat/messages_controller"
require_relative "../app/controllers/demo_health_controller"
require_relative "../app/controllers/demo_traffic_controller"
require_relative "../app/controllers/demo_work_controller"
require_relative "../app/controllers/ingest/base_controller"
require_relative "../app/controllers/ingest/traces_controller"
require_relative "../app/controllers/internal/queries_controller"
require_relative "../app/controllers/logs_controller"
require_relative "../app/controllers/mock_agent/base_controller"
require_relative "../app/controllers/mock_agent/conversations_controller"
require_relative "../app/controllers/mock_agent/messages_controller"
require_relative "../app/controllers/sessions_controller"
require_relative "../app/controllers/traces_controller"
# <<< snails generate
