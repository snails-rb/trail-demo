module Ingest
  class TracesController < BaseController
    def create
      rows = OtlpTracesDecoder.new(parsed_body).rows
      if too_many_spans?(rows)
        reject_ingest("too_many_spans", :content_too_large, rows: rows.length, message: "too many spans")
      else
        TraceSpan.insert_rows!(rows)
        head(:ok)
      end
    rescue OtlpTracesDecoder::InvalidEnvelope => failure
      reject_ingest("invalid_body", :bad_request, message: failure.message)
    rescue Sqlx::RecordInvalid => failure
      reject_ingest("invalid_spans", :unprocessable_content, rows: rows.nil? ? nil : rows.length, message: failure.record.errors.join(", "))
    end
  end
end
