# Loads every ActiveJob subclass under app/jobs/.
# >>> snails generate
# scan: jobs/**/*
require_relative "../app/jobs/count_trace_spans_job"
require_relative "../app/jobs/demo_failure_job"
require_relative "../app/jobs/demo_slow_job"
require_relative "../app/jobs/demo_traffic_job"
require_relative "../app/jobs/prune_log_records_job"
require_relative "../app/jobs/prune_trace_spans_job"
# <<< snails generate
