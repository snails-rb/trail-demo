# The log filter contract: internal requests, delivery/maintenance jobs, and
# route misses never reach the storage transport; demo work and app events do.
# The cases use a recording transport, so the filter is tested without SQLite.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class InternalLogFilterTest < Snails::Harness::IntegrationTest
    # The storage stand-in: keeps each batch the filter forwards.
    class RecordingTransport
      attr_reader :batches

      def initialize
        @batches = []
      end

      def deliver(batch)
        @batches << batch
      end
    end

    def record(event, fields: {}, context: {})
      Snails::Logger::Record.new(
        :info,
        event,
        "hello",
        fields: fields,
        context: context,
        time: Time.utc(2026, 12, 5, 12, 0, 0)
      )
    end

    def request_record(controller, action, method: "GET", status: 200)
      record(
        "request.completed",
        fields: {
          "http.request.method" => method,
          "http.response.status_code" => status
        },
        context: {
          "snails.controller" => controller,
          "snails.action" => action
        }
      )
    end

    # Internal reads, delivery jobs, route misses, and CORS preflight are not
    # demo work, so the inner transport receives nothing.
    test "drops internal requests, jobs, and route misses" do
      inner = RecordingTransport.new
      filter = InternalLogFilter.new(inner)
      filter.deliver(Snails::Logger::Batch.new("filter-drop", [
        request_record("LogsController", "index"),
        request_record("TracesController", "show"),
        request_record("SessionsController", "create", method: "POST"),
        record("request.completed", fields: {
          "http.request.method" => "GET",
          "http.response.status_code" => 404
        }),
        request_record("TracesController", "index", method: "OPTIONS"),
        record("job.finished", context: { "snails.job.name" => "Snails::LogDeliveryJob" }),
        record("job.finished", context: { "snails.job.name" => "PruneTraceSpansJob" })
      ]))
      assert_equal(0, inner.batches.length)
    end

    # A demo request, the demo workload job, and an app event reach the storage
    # transport as one batch with the original delivery id.
    test "keeps demo requests, the workload job, and app events" do
      inner = RecordingTransport.new
      filter = InternalLogFilter.new(inner)
      filter.deliver(Snails::Logger::Batch.new("filter-keep", [
        request_record("TracesController", "create", method: "POST", status: 202),
        record("job.finished", context: { "snails.job.name" => "CountTraceSpansJob" }),
        record("demo.traffic")
      ]))
      assert_equal(1, inner.batches.length)
      assert_equal(3, inner.batches[0].records.length)
      assert_equal("filter-keep", inner.batches[0].id)
    end

    # Filtering one record keeps the batch id; the storage transport upserts
    # the kept rows under the same batch key on a retry.
    test "keeps the batch id when a record is filtered" do
      inner = RecordingTransport.new
      filter = InternalLogFilter.new(inner)
      filter.deliver(Snails::Logger::Batch.new("filter-mixed", [
        request_record("LogsController", "index"),
        request_record("TracesController", "create", method: "POST", status: 202)
      ]))
      assert_equal(1, inner.batches.length)
      assert_equal("filter-mixed", inner.batches[0].id)
      assert_equal(1, inner.batches[0].records.length)
      assert_equal("TracesController", inner.batches[0].records[0].fields["snails.controller"])
    end
  end
end
