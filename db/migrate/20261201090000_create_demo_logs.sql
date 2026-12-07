-- Synthetic demo logs for the query agent demo. The table and views keep the
-- telemetry log contract so the private agent can run the SQL it already
-- writes; the demo fixes account_id to 1 and seeds synthetic rows only.
CREATE TABLE IF NOT EXISTS log_records (
  account_id INTEGER NOT NULL,
  ts TEXT NOT NULL,
  service TEXT NOT NULL,
  host TEXT NOT NULL,
  pid INTEGER,
  level TEXT NOT NULL,
  event TEXT NOT NULL,
  request_id TEXT,
  message TEXT NOT NULL,
  fields TEXT NOT NULL DEFAULT '{}',
  batch_id TEXT NOT NULL,
  seq INTEGER NOT NULL,
  schema_version INTEGER NOT NULL DEFAULT 1,
  trace_id TEXT,
  span_id TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS index_log_records_batch ON log_records (account_id, service, host, batch_id, seq);
CREATE INDEX IF NOT EXISTS index_log_records_on_level_and_ts ON log_records (level, ts);
CREATE INDEX IF NOT EXISTS index_log_records_on_request_id ON log_records (request_id) WHERE request_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS index_log_records_on_ts ON log_records (ts);
CREATE INDEX IF NOT EXISTS index_log_records_on_service_and_ts ON log_records (service, ts);
CREATE INDEX IF NOT EXISTS index_log_records_on_job_ts ON log_records (ts) WHERE event LIKE 'job.%';
CREATE INDEX IF NOT EXISTS index_log_records_on_account_and_ts ON log_records (account_id, ts);
CREATE INDEX IF NOT EXISTS index_log_records_on_trace_id ON log_records (trace_id) WHERE trace_id IS NOT NULL;

CREATE VIEW log_tail AS
SELECT account_id, ts, service, host, pid, level, event, request_id, trace_id, span_id, message, fields, schema_version
FROM log_records
ORDER BY ts DESC;

CREATE VIEW log_request AS
SELECT account_id, ts, service, host, request_id, trace_id, span_id, event, level, message,
       json_extract(fields, '$."http.request.method"') AS method,
       json_extract(fields, '$."url.path"') AS path,
       json_extract(fields, '$."http.response.status_code"') AS status,
       json_extract(fields, '$."snails.duration_ms"') AS duration_ms,
       json_extract(fields, '$."snails.db_ms"') AS db_ms
FROM log_records
WHERE request_id IS NOT NULL;

CREATE VIEW log_job AS
SELECT account_id, ts, service, host, trace_id, span_id, event, level, message,
       json_extract(fields, '$."snails.job.name"') AS job_name,
       json_extract(fields, '$."snails.job.id"') AS job_id,
       json_extract(fields, '$."snails.job.attempt"') AS attempt,
       json_extract(fields, '$."snails.job.status"') AS status,
       json_extract(fields, '$."snails.duration_ms"') AS duration_ms,
       json_extract(fields, '$."snails.db_ms"') AS db_ms
FROM log_records
WHERE event LIKE 'job.%';

CREATE VIEW log_error AS
SELECT account_id, ts, service, host, level, event, request_id, trace_id, span_id, message, fields
FROM log_records
WHERE level IN ('warn', 'error', 'fatal')
ORDER BY ts DESC;
