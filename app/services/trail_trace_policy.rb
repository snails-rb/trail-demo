# Drop Trail's own requests, queue and log table spans, delivery and maintenance
# jobs, and route misses before they reach the transport. The policy sees one
# finished batch: `keep_span?` drops leaf spans, then `keep_trace?` drops the
# rest of a trace together. A child delivered in an earlier batch cannot be
# recalled, so the trace list only shows traces with a root and retention
# removes orphan children.
#
# InternalOperations owns the controller/action, job, and table identities, so
# the policy, the log sink, and the trace API agree on what is internal.
class TrailTracePolicy < Snails::Tracer::TracePolicy
  # Drop database spans that belong to Trail's own queue or log tables.
  def keep_span?(span)
    !internal_table_span?(span)
  end

  # Drop Trail's own requests, internal jobs, and route misses together with their
  # same-batch children. A rootless fragment is kept; it belongs to a trace
  # whose root arrived in another batch.
  def keep_trace?(trace)
    root = trace.root
    return true if root.nil?

    !internal_request?(root) &&
      !internal_job?(root) &&
      !route_miss?(root)
  end

  private

  def internal_request?(span)
    InternalOperations.internal_request?(
      span.attributes["snails.controller"],
      span.attributes["snails.action"]
    )
  end

  # A trace-delivery or maintenance job's own trace is internal; it does not
  # become demo trace data. The demo workload job (CountTraceSpansJob) keeps
  # its trace.
  def internal_job?(span)
    InternalOperations.internal_job?(span.attributes["snails.job.name"])
  end

  # A route miss has no matched route and answers 404. Both conditions matter:
  # a 404 from a matched controller is trace data and stays.
  def route_miss?(span)
    return false unless span.attributes["http.route"].nil?

    span.attributes["http.response.status_code"] == 404
  end

  def internal_table_span?(span)
    InternalOperations.internal_table_query?(
      span.attributes["db.query.summary"]
    )
  end
end
