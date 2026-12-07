# Log sink batch identity: the sink writes the core delivery batch id and the
# record index as its upsert key. The cases use the real SQLite store and the
# transport; no HTTP boundary is involved.
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class LogTransportTest < Snails::Harness::IntegrationTest
    def tables
      [ "log_records" ]
    end

    # One structured record with a fixed time so the row is stable.
    def record(fields)
      Snails::Logger::Record.new(
        :info,
        "demo.event",
        "hello",
        fields: fields,
        time: Time.utc(2026, 12, 5, 12, 0, 0)
      )
    end

    # One complete log row at the storage boundary, with the account and time
    # the retention case varies.
    def log_row(account_id:, ts:, batch_id:)
      {
        account_id: account_id,
        ts: ts,
        service: "log-test",
        host: "log-test",
        pid: 1,
        level: "info",
        event: "demo.event",
        message: "hello",
        fields: {},
        batch_id: batch_id,
        seq: 0,
        schema_version: 1
      }
    end

    def deliver(transport, batch_id, records)
      transport.deliver(Snails::Logger::Batch.new(batch_id, records))
    end

    # The sink writes the delivery batch id and each record's index as seq.
    test "writes the batch id and sequence from the delivery batch" do
      transport = LogRecordTransport.new(account_id: 99, service: "log-test", host: "log-test")
      deliver(transport, "batch-99", [ record({ "a" => "1" }), record({ "b" => "2" }) ])
      rows = log_rows(99)
      assert_equal(2, rows.length)
      assert_equal([ "batch-99", "batch-99" ], rows.map { |row| row["batch_id"] })
      assert_equal([ 0, 1 ], rows.map { |row| row["seq"] })
    end

    # A retry that keeps the batch id and rows upserts instead of duplicating.
    test "upserts the same rows when the batch id is retried" do
      transport = LogRecordTransport.new(account_id: 98, service: "log-test", host: "log-test")
      deliver(transport, "batch-98", [ record({ "a" => "1" }) ])
      deliver(transport, "batch-98", [ record({ "a" => "1" }) ])
      assert_equal(1, log_rows(98).length)
    end

    # Different delivery batches are different upsert keys even with the same
    # record content.
    test "keeps two rows for different batch ids" do
      transport = LogRecordTransport.new(account_id: 97, service: "log-test", host: "log-test")
      deliver(transport, "batch-97a", [ record({ "a" => "1" }) ])
      deliver(transport, "batch-97b", [ record({ "a" => "1" }) ])
      rows = log_rows(97)
      assert_equal(2, rows.length)
      assert_not_equal(rows[0]["batch_id"], rows[1]["batch_id"])
    end

    # Retention deletes only the requested account's old rows; another
    # account's old row and the same account's recent row stay.
    test "prunes old log rows for one account" do
      old = Time.now.utc - (8 * 24 * 60 * 60)
      recent = Time.now.utc
      LogRecord.insert_rows!([
        log_row(account_id: 95, ts: old, batch_id: "prune-95-old"),
        log_row(account_id: 95, ts: recent, batch_id: "prune-95-new"),
        log_row(account_id: 96, ts: old, batch_id: "prune-96-old")
      ])

      deleted = LogRecord.prune_before!(
        Time.now.utc - (7 * 24 * 60 * 60),
        account_id: 95
      )

      assert_equal(1, deleted)
      assert_equal(1, log_rows(95).length)
      assert_equal(1, log_rows(96).length)
    end

    def log_rows(account_id)
      Sqlx::Base.rows_by_sql(
        "SELECT batch_id, seq FROM log_records WHERE account_id = ? ORDER BY rowid",
        [ account_id ]
      )
    end
  end
end
