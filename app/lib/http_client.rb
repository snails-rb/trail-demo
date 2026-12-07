# One HTTP request to an internal service. The client owns the request shape,
# the trace headers, and the transport-failure mapping; a caller supplies
# the service address, token, timeouts, and span identity.
require "net/http"
require "openssl"
require "uri"

class HttpClient
  # The status a transport failure reports is the caller's contract: the
  # query agent maps it to an HTTP gateway status, the loopback demo work uses
  # 0 because it never reaches a browser.
  def initialize(base_url:, token:, open_timeout_seconds:, read_timeout_seconds:,
                 span_name:, span_attributes: {}, failure_status: 502,
                 timeout_status: 504, timeout_message: "request timed out",
                 failure_message: "request is unavailable")
    @base_url = base_url.delete_suffix("/")
    @token = token
    @open_timeout_seconds = open_timeout_seconds
    @read_timeout_seconds = read_timeout_seconds
    @span_name = span_name
    @span_attributes = span_attributes
    @failure_status = failure_status
    @timeout_status = timeout_status
    @timeout_message = timeout_message
    @failure_message = failure_message
  end

  def get(path)
    request("GET", path, nil)
  end

  def post(path, body)
    request("POST", path, body)
  end

  private

  def request(method, path, body)
    uri = URI(@base_url + path)
    Snails.tracer.in_span(
      @span_name,
      kind: :client,
      attributes: span_attributes(method, uri)
    ) do |span|
      response = Net::HTTP.start(
        uri.host,
        uri.port,
        use_ssl: uri.scheme == "https",
        open_timeout: @open_timeout_seconds,
        read_timeout: @read_timeout_seconds,
        write_timeout: @read_timeout_seconds
      ) do |http|
        http.request(build_request(method, uri, body))
      end
      span.set_status(response.code.to_i >= 500 ? :error : :ok)
      HttpResult.response(status: response.code.to_i, body: response.body.to_s)
    end
  rescue Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout
    HttpResult.failure(status: @timeout_status, message: @timeout_message)
  rescue URI::InvalidURIError, SocketError, SystemCallError, OpenSSL::SSL::SSLError,
         Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Net::ProtocolError, IOError
    HttpResult.failure(status: @failure_status, message: @failure_message)
  end

  def build_request(method, uri, body)
    headers = { "Authorization" => "Bearer " + @token }
    headers["Content-Type"] = "application/json" if !body.nil?
    headers.merge!(Snails.tracer.trace_headers)

    http_request = if method == "POST"
      Net::HTTP::Post.new(uri, headers)
    elsif method == "GET"
      Net::HTTP::Get.new(uri, headers)
    else
      raise ArgumentError, "unsupported HTTP method: #{method}"
    end
    http_request.body = body if !body.nil?
    http_request
  end

  def span_attributes(method, uri)
    attributes = {
      "http.request.method" => method,
      "url.path" => uri.path
    }
    attributes["url.query"] = uri.query unless uri.query.nil?
    @span_attributes.each do |key, value|
      attributes[key] = value
    end
    attributes
  end
end
