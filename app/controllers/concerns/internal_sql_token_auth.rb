# The internal SQL endpoint's bearer token. It is one static deployment value,
# separate from the OTLP ingest token and the query agent's operator token.
# A deployment without the value closes the endpoint with 401. The controller
# registers the filter itself.
module InternalSqlTokenAuth
  private

  def authenticate_internal_sql_token!
    reject_unauthorized unless bearer_token_matches?(Snails.app.internal_sql_token)
  end
end
