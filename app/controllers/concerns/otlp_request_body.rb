# The OTLP/HTTP request envelope contract shared by ingest endpoints:
# application/json only and a 5 MiB body. The framework has already parsed a
# valid object into `request.request_parameters` before the controller filters
# run; malformed JSON is the dispatcher's 400, not an app rejection.
module OtlpRequestBody
  include JsonRequestGuard

  MAX_BODY_BYTES = 5 * 1024 * 1024
  SPAN_LIMIT = 10_000

  private

  # Validate the envelope and keep the parsed body for the action. The filter
  # ends the chain with the matching 4xx, so an action sees only a valid body.
  def parse_body
    error = json_request_body_error(MAX_BODY_BYTES)
    if error == :unsupported_media_type
      reject_ingest("unsupported_content_type", :unsupported_media_type, message: "unsupported content type")
    elsif error == :content_too_large
      reject_ingest("body_too_large", :content_too_large, message: "body too large")
    else
      @parsed_body = parsed_json_body
    end
  end

  # The parsed envelope for the action. The filter is the only writer.
  def parsed_body
    @parsed_body
  end

  # Whether one request decodes to more spans than the contract allows.
  def too_many_spans?(rows)
    rows.length > SPAN_LIMIT
  end

  private_constant :MAX_BODY_BYTES, :SPAN_LIMIT
end
