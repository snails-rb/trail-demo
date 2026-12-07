# The ingest rejection response and its local log line in one place. The event
# name and its fields are the query contract; the response message is the
# caller's.
module IngestRejection
  private

  # The 401 that also records the rejection reason. RFC 9110 requires the
  # challenge header.
  def reject_unauthorized
    headers["WWW-Authenticate"] = 'Bearer realm="trail"'
    reject_ingest("unauthorized", :unauthorized, message: "unauthorized")
  end

  # Finish the request with a JSON error and one `ingest.rejected` log line.
  # rows is nil when the decoder has not produced rows yet; it is omitted
  # rather than written as 0, which would mean "decoded, found none".
  def reject_ingest(reason, status, rows: nil, message: nil)
    fields = {
      "ingest.reason" => reason,
      "url.path" => request.path,
      "http.response.status_code" => Snails::Utils::SYMBOL_TO_STATUS_CODE[status]
    }
    fields["ingest.rows"] = rows unless rows.nil?
    fields["ingest.detail"] = message unless message.nil?
    Snails.logger.warn("ingest rejected: " + reason, event: "ingest.rejected", fields: fields)
    render(json: { error: message.nil? ? reason : message }, status: status)
  end
end
