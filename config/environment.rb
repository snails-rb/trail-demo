# App environment — the environment-dependent wiring, run once at boot.
#
# Settings (values) are in config/application.rb; this file decides what to
# wire for the current mode: the logger settings, the job queue adapter, the
# mailer provider, and the boot settings below. It is app-owned — sync never
# rewrites it.
#
# Reopening `Snails::Main` here replaces the default entry behavior: boot
# requires this file last, so the last definition wins.
#
#   module Snails
#     module Main
#       def self.dispatch(req, res)
#         # ... the app's own pipeline
#       end
#     end
#   end

# Boot settings — read them at call time; never capture one into a load-time
# constant.
#
# SNAILS_ENV (development|test|staging|production) is read on first use.
# The process zone: stored UTC instants are presented in this zone, and the
# app reads the zone back as `Snails.app.time_zone`. An unknown name raises
# here, so a typo fails at boot instead of leaving the process in UTC.
Snails.time_zone = "UTC"

# Signing key — `Snails.app.session_secret` is this app's optional reader.
# An empty value closes the session paths with 503. A deployment that wants
# sessions to be required can check it in `validate_settings!`.

# Logging — every call writes a local line (stderr by default, tagged with
# the request id while a request runs) and, once a transport is set, a
# structured record that the job stack delivers to the destination in
# batches. Without a level the mode decides: development writes debug,
# every other mode writes info and above. There is no level env variable —
# set the slots here.
#
# Remote delivery stays off until a transport is set; the core ships an
# OTLP/HTTP one. Its endpoint is the receiver's base address — the transport
# appends the logs path itself. Endpoint and token are app-owned readers in
# config/application.rb — never write their values into this file:
#
#   Snails.logger.host_name = "api-1"
#   Snails.logger.transport = Snails::Logger::OTLPTransport.new(
#     endpoint: Snails.app.otlp_endpoint!,
#     token: Snails.app.otlp_token!
#   )

# Log sink — the demo writes request, job, and app logs into
# log_records. InternalLogFilter drops internal traffic; LogRecordTransport
# stores the kept batch through LogRecordBatch. The log API and the query
# agent read the same table. A fixed host name keeps the rows stable across
# container restarts.
Snails.logger.host_name = Snails.app.log_host_name
Snails.logger.transport = InternalLogFilter.new(LogRecordTransport.new(account_id: LogRecord::DEMO_ACCOUNT_ID))

# Job queue — SQLite-backed so queued work survives a restart and any process
# with the same database can drain it. The queue tables ship in the initial
# schema.
ActiveJob.queue_adapter = ActiveJob::DatabaseQueue

# Retention — one daily run for finished queue rows, one for trace spans, and
# one for app log rows. The scheduler enqueues the job and the worker
# thread runs it; the log prune runs after the trace prune so the two deletes
# do not meet in the same second.
ActiveJob.recurring(Snails::Queue::PruneJob, 1.day)
ActiveJob.recurring(PruneTraceSpansJob, schedule: "0 12 * * *")
ActiveJob.recurring(PruneLogRecordsJob, schedule: "0 13 * * *")

# Demo driver — real demo traffic runs every 30 seconds. It reads the app's
# log and trace tables, enqueues the demo jobs, and leaves a
# normal/slow/error trail. Test mode and the browser tests disable it; a
# deployment sets DEMO_DRIVER=1. The deploy runbook runs one POST /demo/traffic
# after boot so the live demo is not empty before the first interval.
if !Snails.env.test? && Snails.app.demo_driver?
  ActiveJob.recurring(DemoTrafficJob, 30)
end

# CORS — the Trail UI is a separate static app, so the browser needs an
# explicit policy to read the trace API. The session cookie requires
# credentials, so origins are exact scheme://host[:port] values and "*" is
# rejected by the policy. Local development defaults to the Vite origins; a
# deployment sets TRAIL_CORS_ORIGINS to its UI origin.
Snails.cors = Snails::Cors::Policy.new(
  origins: Snails.app.cors_origins,
  allowed_methods: [ "GET", "POST", "DELETE", "OPTIONS" ],
  allowed_headers: [ "Content-Type", "Authorization" ],
  allow_credentials: true,
  max_age: 600
)

# Chat abuse limits — declarations live in config/initializers/rate_limit.rb.
require_relative "./initializers/rate_limit"

# Chat abuse responses — keep the BFF's JSON error shape (see
# ApplicationController#reject_request) and add Retry-After on throttles.
ActionDispatch::RateLimit.throttled_responder = ->(req, retry_after) {
  body = ActionController::JsonRender.encode({ "error" => "too many requests" })
  headers = {
    "Content-Type" => "application/json; charset=utf-8",
    "Retry-After" => retry_after.to_s
  }
  [ 429, headers, body ]
}

# Chat agent — `Snails.app.mock_agent?` is the mode rule. Development and
# test use the in-app mock; production points the BFF at the private agent.

# Tracing — Trail sends its request, database, and job traces to the ingest
# endpoint. The trace policy keeps the collector routes, internal jobs,
# queue, and log-table spans out of that stream. Tracing stays off when either
# value is absent; the test harness uses a file capture instead so the
# live-server cases can inspect the trace.
#
# The demo shows parameterized SQL text. Bound values stay placeholders; the
# core never puts a bound value on the span.
Snails.tracer.db_query_text = true
Snails.tracer.trace_policy = TrailTracePolicy.new

if Snails.env.test?
  Snails.tracer.transport = TraceFileCapture.new(
    File.expand_path("../tmp/test-traces.jsonl", __dir__)
  )
  Snails.tracer.sample_rate = 1.0
elsif Snails.app.trail_otlp_configured?
  Snails.tracer.transport = Snails::Tracer::OTLPTransport.new(
    endpoint: Snails.app.trail_otlp_endpoint,
    token: Snails.app.ingest_token!
  )
  Snails.tracer.sample_rate = Snails.app.trail_sample_rate
end

# Mail delivery — register a provider here, or CaptureMethod to collect
# without sending. A delivery with nothing registered raises.
# In test mode the harness captures deliveries into tmp/mail-capture.jsonl
# instead of sending.
ActionMailer::Base.delivery_method = ActionMailer::DeliveryLog if Snails.env.test?

# The framework does not call the settings check; this app runs it once here,
# after all wiring, so a bad session TTL fails boot instead of a request.
Snails.app.validate_settings!
