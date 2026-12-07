# The development/test mock query agent. It implements the upstream
# conversation contract with deterministic answers, so local development and
# Playwright can run the browser flow without the private agent service. The
# mock calls the same ReadOnlyQuery service the real agent reaches over
# `/internal/queries`.
#
# State lives in this process; the demo is a single shared account. The live
# deployment sets MOCK_AGENT=0 and points the BFF at the private agent service.
require "securerandom"

module MockAgentService
  CONVERSATIONS = {}

  def self.enabled?
    Snails.app.mock_agent?
  end

  def self.create_conversation
    id = "c_" + SecureRandom.hex(4)
    CONVERSATIONS[id] = {
      "id" => id,
      "created_at" => Time.now.utc.strftime("%Y-%m-%d %H:%M:%S"),
      "turns" => []
    }
    CONVERSATIONS[id]
  end

  def self.list
    CONVERSATIONS.values.map do |conversation|
      preview = ""
      turn = conversation["turns"].last
      if !turn.nil?
        preview = turn["user"]
      end
      {
        "id" => conversation["id"],
        "created_at" => conversation["created_at"],
        "preview" => preview
      }
    end
  end

  def self.find(id)
    CONVERSATIONS[id]
  end

  def self.add_message(id, message)
    conversation = CONVERSATIONS[id]
    return nil if conversation.nil?

    message_id = "m_" + SecureRandom.hex(6)
    kind = kind_for(message)
    sql = sql_for(kind)
    result = ReadOnlyQuery.run(sql, limit: 100)
    answer = answer_text(result, kind)
    turn = {
      "message_id" => message_id,
      "status" => "answered",
      "user" => message,
      "reply" => "I ran the query below.",
      "answer" => answer,
      "elapsed_s" => 0.0,
      "options" => [],
      "time_range" => {},
      "attachments" => [],
      "evidence" => {
        "sql" => sql,
        "columns" => result.columns,
        "rows" => result.rows,
        "row_count" => result.row_count,
        "truncated" => result.truncated?,
        "trace_id" => Snails.tracer.trace_id
      },
      "usage" => {
        "model" => "mock",
        "prompt_tokens" => 0,
        "completion_tokens" => 0,
        "cost_micros" => 0
      }
    }
    conversation["turns"] << turn
    turn
  end

  # The conversation response uses the same user/assistant message split as the
  # real agent. Optional fields are always present so the UI parser has one
  # shape.
  def self.messages(conversation)
    messages = []
    conversation["turns"].each do |turn|
      messages << {
        "role" => "user",
        "content" => turn["user"],
        "message_id" => turn["message_id"]
      }
      messages << {
        "role" => "assistant",
        "message_id" => turn["message_id"],
        "status" => turn["status"],
        "reply" => turn["reply"],
        "answer" => turn["answer"],
        "elapsed_s" => turn["elapsed_s"],
        "options" => turn["options"],
        "time_range" => turn["time_range"],
        "attachments" => turn["attachments"],
        "evidence" => turn["evidence"],
        "usage" => turn["usage"]
      }
    end
    messages
  end

  # The suggested questions select one demo view. A free-form question falls
  # back to a service count. The answer summary follows the same branch, so the
  # local mock returns a natural-language answer and evidence like the live
  # agent instead of only a result table.
  def self.kind_for(message)
    text = message.downcase
    if text.include?("what did") || text.include?("last 10 minutes")
      :tail
    elsif text.include?("error")
      :errors
    elsif text.include?("slow")
      :slow
    elsif text.include?("job") || text.include?("failed")
      :jobs
    elsif text.include?("warning") || text.include?("warn")
      :warnings
    else
      :services
    end
  end

  def self.sql_for(kind)
    case kind
    when :tail
      "SELECT ts, service, event, message, trace_id, request_id FROM log_tail " \
        "WHERE ts >= datetime('now', '-10 minutes') ORDER BY ts DESC LIMIT 20"
    when :errors
      "SELECT service, COUNT(*) AS errors FROM log_error " \
        "WHERE ts >= datetime('now', '-1 hour') GROUP BY service ORDER BY errors DESC"
    when :slow
      "SELECT service, path, duration_ms, trace_id, request_id FROM log_request " \
        "WHERE ts >= datetime('now', '-15 minutes') ORDER BY duration_ms DESC LIMIT 5"
    when :jobs
      "SELECT service, job_name, attempt, trace_id FROM log_job " \
        "WHERE status = 'failed' AND ts >= date('now') ORDER BY ts DESC"
    when :warnings
      "SELECT service, COUNT(*) AS warnings FROM log_error " \
        "WHERE level = 'warn' GROUP BY service ORDER BY warnings DESC"
    else
      "SELECT service, COUNT(*) AS lines FROM log_tail " \
        "GROUP BY service ORDER BY lines DESC"
    end
  end

  # A short English answer that summarizes the same rows the live agent would
  # return. The UI renders the full SQL and result below it as evidence.
  def self.answer_text(result, kind)
    if !result.ok?
      return "The demo query failed: #{result.error}"
    end

    rows = result.rows
    columns = result.columns
    if rows.length == 0
      return empty_answer(kind)
    end

    text = case kind
    when :tail
      latest = rows[0]
      event = cell_text(latest, columns, "event")
      service = cell_text(latest, columns, "service")
      ts = cell_text(latest, columns, "ts")
      services = rows.map { |row| cell_text(row, columns, "service") }.uniq
      "In the last 10 minutes, the app logged #{rows.length} rows across " \
        "#{services.length} services.\n\n" \
        "The latest was `#{event}` from `#{service}` at #{ts} UTC.\n\n" \
        "The result table has the full list."
    when :errors
      "The top services by error count in the last hour were " \
        "#{top_rows(rows, columns, "service", "errors")}.\n\n" \
        "The result table has the full breakdown."
    when :slow
      first = rows[0]
      "The slowest request in the last 15 minutes was " \
        "`#{cell_text(first, columns, "path")}` from " \
        "`#{cell_text(first, columns, "service")}` at " \
        "#{cell_text(first, columns, "duration_ms")} ms.\n\n" \
        "The next slowest rows are in Result."
    when :jobs
      first = rows[0]
      "There were #{rows.length} failed job rows today. " \
        "The latest was `#{cell_text(first, columns, "job_name")}` from " \
        "`#{cell_text(first, columns, "service")}` on attempt " \
        "#{cell_text(first, columns, "attempt")}.\n\n" \
        "The result table has the full list."
    when :warnings
      "The top services by warning count were " \
        "#{top_rows(rows, columns, "service", "warnings")}.\n\n" \
        "The result table has the full breakdown."
    else
      first = rows[0]
      "The busiest service was `#{cell_text(first, columns, "service")}` " \
        "with #{cell_text(first, columns, "lines")} lines.\n\n" \
        "The result table has the full breakdown."
    end

    if result.truncated?
      text = "#{text}\n\n(result truncated at #{result.row_count} rows)"
    end
    text
  end

  def self.empty_answer(kind)
    case kind
    when :tail
      "No log rows matched in the last 10 minutes. The demo driver may not have run yet."
    when :errors
      "No error rows matched in the last hour."
    when :slow
      "No request rows matched in the last 15 minutes."
    when :jobs
      "No failed jobs matched today."
    when :warnings
      "No warning rows matched."
    else
      "No log rows matched."
    end
  end

  def self.cell(row, columns, name)
    index = columns.index(name)
    index.nil? ? nil : row[index]
  end

  # A SQL cell is untyped, so the answer text converts it at the read.
  def self.cell_text(row, columns, name)
    cell(row, columns, name).to_s
  end

  def self.top_rows(rows, columns, name, count_name)
    rows.first(3).map do |row|
      "#{cell_text(row, columns, name)} (#{cell_text(row, columns, count_name)})"
    end.join(", ")
  end

  private_class_method :kind_for, :sql_for, :answer_text, :empty_answer, :cell,
                       :cell_text, :top_rows
end
