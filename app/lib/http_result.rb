# One HTTP call's outcome. A transport failure (`failed?`) is separate from an
# HTTP error response: a 4xx or 5xx that arrived is a response with a status
# and body, while a timeout or refused connection has the status the client
# chooses and no body.
class HttpResult
  # Internal: use `response` or `failure`.
  def initialize(status:, body:, error:)
    @status = status
    @body = body
    @error = error
  end

  def self.response(status:, body:)
    new(status: status, body: body, error: nil)
  end

  def self.failure(status:, message:)
    new(status: status, body: "", error: message)
  end

  def failed? = !@error.nil?

  def status = @status

  def body = @body

  def error = @error

  private_class_method :new
end
