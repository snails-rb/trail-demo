# Decode an OTLP/HTTP traces JSON body into span rows for storage. The envelope
# is resourceSpans -> scopeSpans -> spans; each OTLP span becomes one TraceSpan
# row. The resource supplies service and host; each span supplies its identity,
# timing, status, attributes, and events.
#
# Only scalar attribute values are stored in this prototype. Arrays and nested
# key/value lists are accepted at the envelope boundary and left out of the
# attribute bag; malformed containers and values are rejected. The OTLP field
# names stay intact in the stored event bag.
class OtlpTracesDecoder
  # A valid JSON object with the wrong OTLP structure. The controller answers
  # 400; a structurally valid envelope with bad span values reaches the form
  # and gets 422 instead.
  class InvalidEnvelope < StandardError
  end

  def initialize(body)
    @body = body
  end

  # Every OTLP span in the envelope as one span row. An empty resourceSpans
  # array is a successful empty batch; a missing or non-array container is a
  # malformed envelope.
  def rows
    raise InvalidEnvelope, "body must be an object" unless @body.is_a?(Hash)

    resource_spans = @body["resourceSpans"]
    raise InvalidEnvelope, "resourceSpans must be an array" unless resource_spans.is_a?(Array)

    resource_spans.flat_map do |resource_span|
      unless resource_span.is_a?(Hash)
        raise InvalidEnvelope, "resourceSpans entries must be objects"
      end

      resource = resource_attributes(resource_span)
      service = resource["service.name"]
      service = "unknown" if service.nil? || service == ""
      host = resource["host.name"]
      host = "unknown" if host.nil? || host == ""

      scope_spans = resource_span["scopeSpans"]
      raise InvalidEnvelope, "scopeSpans must be an array" unless scope_spans.is_a?(Array)

      scope_spans.flat_map do |scope_span|
        raise InvalidEnvelope, "scopeSpans entries must be objects" unless scope_span.is_a?(Hash)

        otlp_spans = scope_span["spans"]
        raise InvalidEnvelope, "spans must be an array" unless otlp_spans.is_a?(Array)

        otlp_spans.map do |otlp_span|
          raise InvalidEnvelope, "spans entries must be objects" unless otlp_span.is_a?(Hash)

          span_row(otlp_span, resource, service, host)
        end
      end
    end
  end

  private

  def span_row(otlp_span, resource, service, host)
    {
      "trace_id" => otlp_span["traceId"],
      "span_id" => otlp_span["spanId"],
      "parent_span_id" => optional_id(otlp_span["parentSpanId"]),
      "service" => service,
      "host" => host,
      "name" => otlp_span["name"],
      "kind" => kind_label(otlp_span["kind"]),
      "start_unix_nano" => unix_nano(otlp_span["startTimeUnixNano"]),
      "end_unix_nano" => unix_nano(otlp_span["endTimeUnixNano"]),
      "status_code" => status_code(otlp_span["status"]),
      "status_message" => status_message(otlp_span["status"]),
      "attributes" => attributes(otlp_span["attributes"]),
      "events" => events(otlp_span["events"]),
      "resource" => resource,
      "links" => links(otlp_span["links"])
    }
  end

  def resource_attributes(resource_span)
    container = resource_span["resource"]
    return {} if container.nil?
    raise InvalidEnvelope, "resource must be an object" unless container.is_a?(Hash)

    attributes(container["attributes"])
  end

  # A parent span id is optional; an empty value is the root, not an id. A
  # non-string value stays as it arrived so the storage form's declared type
  # rejects it instead of turning it into an id.
  def optional_id(value)
    return nil if value.nil? || value == ""

    value
  end

  # OTLP kind 0 (or a missing field) is the unspecified kind, which OTel treats
  # as internal. A decimal String is accepted too, for clients that send the
  # enum as text. An out-of-range value stays as text so TraceSpanForm can
  # reject it; a non-scalar stays as it arrived and the form's declared type
  # rejects it.
  def kind_label(kind)
    return "internal" if kind.nil? || kind == 0 || kind == "0"

    value = kind.is_a?(Integer) ? kind : nil
    value = kind.to_i if value.nil? && kind.is_a?(String) && kind.match?(/\A[0-9]+\z/)
    return kind if value.nil?

    TraceSpan::KIND_LABELS[value] || value.to_s
  end

  # OTLP carries epoch nanoseconds as a JSON string. A bad value becomes nil;
  # TraceSpanForm rejects the row with 422 rather than the decoder guessing.
  def unix_nano(value)
    return nil if value.nil?
    return value if value.is_a?(Integer)
    return value.to_i if value.is_a?(String) && value.match?(/\A-?[0-9]+\z/)

    nil
  end

  # A status code is an integer in OTLP JSON; a decimal String is accepted too,
  # for clients that send the enum as text. A non-numeric value stays as itself
  # so TraceSpanForm rejects it instead of silently becoming unset.
  def status_code(status)
    return 0 if status.nil?
    raise InvalidEnvelope, "status must be an object" unless status.is_a?(Hash)

    code = status["code"]
    return 0 if code.nil?
    return code if code.is_a?(Integer)
    return code.to_i if code.is_a?(String) && code.match?(/\A[0-9]+\z/)

    code
  end

  def status_message(status)
    return nil if status.nil?

    message = status["message"]
    return nil unless message.is_a?(String)
    return nil if message.empty?

    message
  end

  # OTLP AnyValue -> a scalar. Nested and array values are out of scope for
  # this prototype, so they are left out of the bag instead of stringified.
  def attributes(list)
    return {} if list.nil?
    raise InvalidEnvelope, "attributes must be an array" unless list.is_a?(Array)

    list.each_with_object({}) do |entry, bag|
      raise InvalidEnvelope, "attributes entries must be objects" unless entry.is_a?(Hash)

      key = entry["key"]
      unless key.is_a?(String) && !key.empty?
        raise InvalidEnvelope, "attribute keys must be non-empty strings"
      end

      any_value = entry["value"]
      raise InvalidEnvelope, "attribute values must be objects" unless any_value.is_a?(Hash)

      value = scalar_value(any_value)
      bag[key] = value unless value.nil?
    end
  end

  def scalar_value(any_value)
    if any_value.key?("stringValue")
      value = any_value["stringValue"]
      raise InvalidEnvelope, "stringValue must be a string" unless value.is_a?(String)

      return value
    end
    if any_value.key?("boolValue")
      value = any_value["boolValue"]
      return true if value == true || value == "true"
      return false if value == false || value == "false"

      raise InvalidEnvelope, "boolValue must be true or false"
    end
    if any_value.key?("intValue")
      value = any_value["intValue"]
      return value if value.is_a?(Integer)
      return value.to_i if value.is_a?(String) && value.match?(/\A-?[0-9]+\z/)

      raise InvalidEnvelope, "intValue must be a decimal integer"
    end
    if any_value.key?("doubleValue")
      value = any_value["doubleValue"]
      return value.to_f if value.is_a?(Numeric)
      if value.is_a?(String) && value.match?(/\A-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?\z/)
        return value.to_f
      end

      raise InvalidEnvelope, "doubleValue must be a number"
    end

    nil
  end

  # Events keep the OTLP field names (timeUnixNano, name, attributes) so a
  # reader can compare the stored bag with the wire shape directly.
  def events(list)
    return [] if list.nil?
    raise InvalidEnvelope, "events must be an array" unless list.is_a?(Array)

    list.map do |event|
      raise InvalidEnvelope, "events entries must be objects" unless event.is_a?(Hash)

      {
        "timeUnixNano" => unix_nano(event["timeUnixNano"]),
        "name" => event["name"],
        "attributes" => attributes(event["attributes"])
      }
    end
  end

  # Links are span references on the trace API's vocabulary. The OTLP wire
  # uses traceId and spanId; the stored bag uses trace_id and span_id.
  def links(list)
    return [] if list.nil?
    raise InvalidEnvelope, "links must be an array" unless list.is_a?(Array)

    list.map do |link|
      raise InvalidEnvelope, "links entries must be objects" unless link.is_a?(Hash)

      {
        "trace_id" => link["traceId"],
        "span_id" => link["spanId"],
        "attributes" => attributes(link["attributes"])
      }
    end
  end
end
