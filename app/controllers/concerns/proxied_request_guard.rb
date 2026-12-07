# The loopback-route guard: the public proxy adds X-Forwarded-* headers, so a
# request carrying any of them came through the proxy and is not the app's own
# local caller. One header set is shared so an endpoint cannot guard only one
# header and leave another path open.
module ProxiedRequestGuard
  PROXIED_REQUEST_HEADERS = [
    "X-Forwarded-For",
    "X-Forwarded-Proto",
    "X-Forwarded-Host"
  ].freeze
  private_constant :PROXIED_REQUEST_HEADERS

  private

  # Answer 404 when the request came through the public proxy. `with_body`
  # keeps the ingest endpoint's empty 404 while the JSON endpoints return the
  # app's standard error body.
  def reject_proxied_request!(with_body: true)
    return unless proxied_request?

    if with_body
      reject_request("not_found", :not_found)
    else
      head(:not_found)
    end
  end

  def proxied_request?
    PROXIED_REQUEST_HEADERS.any? do |header|
      !request.headers[header].to_s.empty?
    end
  end
end
