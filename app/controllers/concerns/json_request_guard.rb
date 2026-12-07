# The JSON request envelope shared by the app's JSON endpoints: the request
# must be application/json and within the endpoint's byte limit. The check is
# shared; each endpoint owns its rejection shape and body handling.
module JsonRequestGuard
  MAX_BODY_BYTES = 8 * 1024
  MEDIA_TYPE = "application/json"
  private_constant :MAX_BODY_BYTES, :MEDIA_TYPE

  private

  # End the request with the matching 4xx when the body is not a small JSON
  # object. The render marks the response performed, so the action does not
  # run.
  def require_json_request!(max_bytes: MAX_BODY_BYTES)
    error = json_request_body_error(max_bytes)
    if error == :unsupported_media_type
      reject_request("content type must be application/json", :unsupported_media_type)
    elsif error == :content_too_large
      reject_request("request body is too large", :content_too_large)
    end
  end

  # The shared envelope check. nil means the request is a JSON body within the
  # byte limit; every other answer is the rejection status the caller maps to
  # its own response shape.
  def json_request_body_error(max_bytes)
    if request.media_type != MEDIA_TYPE
      :unsupported_media_type
    elsif request.content_length > max_bytes
      :content_too_large
    end
  end

  # The parsed JSON object the framework put in request_parameters. The shared
  # check above runs first; a malformed body is the dispatcher's 400.
  def parsed_json_body
    request.request_parameters
  end
end
