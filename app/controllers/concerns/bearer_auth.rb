# Bearer token auth for the OTLP ingest endpoints. Trail has one shared token;
# a missing environment value closes ingest instead of opening it. The rejection
# response and log line belong to IngestRejection.
module BearerAuth
  private

  def authenticate_bearer!
    reject_unauthorized unless bearer_token_matches?(IngestToken.current)
  end
end
