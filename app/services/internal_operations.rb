# The requests, jobs, and table queries Trail runs for itself: collector and UI
# reads, delivery and retention jobs, and the queue and log tables. The trace
# policy drops them before storage, the log sink drops their records, and the
# trace API hides stored roots unless the caller asks for internal traces.
#
# The controller/action pairs are the shared identity: trace spans and request
# logs both carry `snails.controller` and `snails.action`. The stored root names
# come from the route table through `Snails::Main.routes_for`, so a path change
# does not need a second list here.
module InternalOperations
  # Controller actions that belong to Trail's own collector or UI work.
  # The trace policy and the log sink both match this list; the keys are the
  # controller names the request span and log record carry.
  INTERNAL_CONTROLLER_ACTIONS = {
    "DemoHealthController" => %w[show].freeze,
    "Ingest::TracesController" => %w[create].freeze,
    "SessionsController" => %w[show create destroy].freeze,
    "TracesController" => %w[index show].freeze,
    "LogsController" => %w[index].freeze,
    "Chat::ConversationsController" => %w[index create show].freeze,
    "MockAgent::ConversationsController" => %w[index create show].freeze
  }.freeze

  # Tables Trail writes on its own schedule. A root database span that touches
  # one of these tables is internal work, not demo trace data.
  TABLES = %w[snails_queue_jobs snails_queue_occurrences log_records].freeze

  # Delivery and maintenance jobs. Their own job traces and log events would
  # run on Trail's schedule, not the demo's.
  JOBS = %w[
    Snails::TraceDeliveryJob Snails::LogDeliveryJob Snails::Queue::PruneJob
    PruneTraceSpansJob PruneLogRecordsJob
  ].freeze

  # The stored root-span names for the internal requests and jobs, derived from
  # the app's route table through `Snails::Main.routes_for`. HEAD is a route
  # lookup for GET but the request span keeps the HEAD verb, so it gets its own
  # stored name.
  def self.root_names
    names = @root_names
    return names unless names.nil?

    names = []
    INTERNAL_CONTROLLER_ACTIONS.each do |controller_name, actions|
      actions.each do |action|
        Snails::Main.routes_for(controller: controller_name, action: action).each do |route|
          names << route.verb + " " + route.pattern
          names << "HEAD " + route.pattern if route.verb == "GET"
        end
      end
    end
    JOBS.each { |job_name| names << job_name + " process" }
    @root_names = names.freeze
    names
  end

  def self.internal_root?(name)
    return false if name.nil?

    root_names.include?(name) || internal_table_query?(name)
  end

  def self.internal_request?(controller_name, action)
    return false if controller_name.nil? || action.nil?

    actions = INTERNAL_CONTROLLER_ACTIONS[controller_name]
    return false if actions.nil?

    actions.include?(action.to_s)
  end

  def self.internal_job?(job_name)
    return false if job_name.nil?

    JOBS.include?(job_name)
  end

  def self.internal_table_query?(summary)
    return false if summary.nil?

    TABLES.any? do |table|
      summary == table ||
        summary.end_with?(" " + table) ||
        summary.end_with?(" \"" + table + "\"")
    end
  end
end
