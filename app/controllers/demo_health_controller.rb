# /up — the framework's liveness answer plus the demo freshness fields. The
# framework controller answers status only; this app reports the newest stored
# log and trace so an operator can tell a quiet demo from a stale one. The trace
# start stays text in the response so the nanosecond value keeps every digit.
# The route table points /up here.
class DemoHealthController < Snails::HealthController
  def show
    latest_trace_start = TraceSpan.latest_start
    render(json: {
      status: "ok",
      demo: {
        latest_log_ts: LogRecord.latest_ts,
        latest_trace_ts: latest_trace_start.nil? ? nil : latest_trace_start.to_s,
        driver: Snails.app.demo_driver
      }
    })
  end
end
