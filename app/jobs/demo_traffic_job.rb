# The demo driver's normal cycle. It calls the app's own loopback workload so
# the log stream carries real request lines, reads the app's own tables, and
# enqueues the demo jobs. The slow and failed jobs are real queue work; their
# logs and traces carry the slow and error shapes the demo needs. The driver
# runs on its own schedule and is also triggered by POST /demo/traffic.
class DemoTrafficJob < ActiveJob::Base
  def self.perform(_data)
    started = Time.now
    normal = DemoWorkClient.get("normal")
    slow = DemoWorkClient.get("slow")
    error = DemoWorkClient.get("error")

    log_count = LogRecord.count
    span_count = TraceSpan.count

    ActiveJob.enqueue(CountTraceSpansJob)
    ActiveJob.enqueue(DemoSlowJob)
    ActiveJob.enqueue(DemoFailureJob)

    Snails.logger.info(
      "demo traffic",
      event: "demo.traffic",
      fields: {
        "demo.log_rows" => log_count,
        "demo.span_count" => span_count,
        "demo.work.normal_status" => normal.status,
        "demo.work.normal_error" => normal.error,
        "demo.work.slow_status" => slow.status,
        "demo.work.slow_error" => slow.error,
        "demo.work.error_status" => error.status,
        "demo.work.error_mode_error" => error.error,
        "snails.duration_ms" => (Time.now - started) * 1000.0
      }
    )
  end
end
