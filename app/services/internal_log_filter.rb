# The log sink's filter: Trail's own requests and delivery/maintenance jobs
# are not demo data. The filter wraps the storage transport, so the storage
# adapter only maps and writes the records it receives.
#
# The filter is separate from the storage adapter because the policy changes
# for a different reason: the internal catalog grows with routes and jobs,
# while the row shape changes with the log table.
class InternalLogFilter
  def initialize(inner)
    @inner = inner
  end

  def deliver(batch)
    kept = batch.records.reject { |record| drop?(record) }
    return if kept.empty?

    if kept.length == batch.records.length
      @inner.deliver(batch)
    else
      @inner.deliver(Snails::Logger::Batch.new(batch.id, kept))
    end
  end

  private

  # Request logs are the app's work except for internal requests. Job and app
  # events stay unless the job is delivery or maintenance work; a failed demo
  # job or a slow query is demo content.
  def drop?(record)
    return true if internal_job?(record)
    return false unless record.event.start_with?("request.")
    return true if route_miss?(record)
    return true if record.fields["http.request.method"] == "OPTIONS"

    InternalOperations.internal_request?(
      record.fields["snails.controller"],
      record.fields["snails.action"]
    )
  end

  def internal_job?(record)
    InternalOperations.internal_job?(record.fields["snails.job.name"])
  end

  # A 404 without a matched controller is a route miss, not app behavior. A
  # 404 from a matched controller stays.
  def route_miss?(record)
    record.fields["http.response.status_code"] == 404 &&
      record.fields["snails.controller"].nil?
  end
end
