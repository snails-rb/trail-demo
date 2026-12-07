# The internal read-only SQL endpoint. The private query agent writes SQL and
# sends it here; the app validates the request, runs the statement on a
# read-only SQLite connection, and returns columns and rows. This is
# server-to-server only; the browser never calls it.
#
# The SQL policy and execution belong to ReadOnlyQuery. This controller owns
# the request shape, authentication, proxy rejection, and responses.
module Internal
  class QueriesController < ApplicationController
    include InternalSqlTokenAuth
    include JsonRequestGuard
    include ProxiedRequestGuard

    ALLOWED_FIELDS = [ "sql", "limit", "timeout_s" ]
    MAX_BODY_BYTES = 64 * 1024
    private_constant :ALLOWED_FIELDS, :MAX_BODY_BYTES

    before_action :reject_proxied_request!
    before_action :authenticate_internal_sql_token!
    before_action :parse_request_body!

    def create
      error = validate_query_request
      if !error.nil?
        reject_request(error, :bad_request)
        return
      end

      body = parsed_request_body
      result = ReadOnlyQuery.run(body["sql"], limit: body["limit"], timeout_s: body["timeout_s"])
      if result.ok?
        render(json: result_json(result))
      elsif result.invalid?
        render(json: { error: result.error }, status: :bad_request)
      else
        render(json: { error: result.error }, status: :unprocessable_content)
      end
    end

    private

    # Checks the media type and body size before the action reads the fields.
    # The framework has already parsed a JSON object into request_parameters;
    # malformed JSON and a non-object root are the dispatcher's 400. Success
    # fills @request_body with the typed body-only view.
    def parse_request_body!
      require_json_request!(max_bytes: MAX_BODY_BYTES)
      @request_body = parsed_json_body unless performed?
    end

    def parsed_request_body
      @request_body
    end

    # The request shape is this controller's boundary: the body is a JSON
    # object and every key is known. The SQL text and the numeric limits are
    # ReadOnlyQuery's contract, so they are not checked twice here.
    def validate_query_request
      parsed_request_body.keys.each do |key|
        if !ALLOWED_FIELDS.include?(key)
          return "unknown request field: " + key
        end
      end
      nil
    end

    def result_json(result)
      {
        columns: result.columns,
        rows: result.rows,
        row_count: result.row_count,
        truncated: result.truncated?,
        now: result.now,
        elapsed_ms: result.elapsed_ms
      }
    end
  end
end
