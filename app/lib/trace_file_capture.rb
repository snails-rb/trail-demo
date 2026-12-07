# Test-only trace sink. The harness runs the server in a separate process, so a
# case cannot set the server's tracer transport directly. Test mode points the
# server's tracer at this file; the case reads the JSON lines back.
#
# Only the fields the trace policy and link cases need are written: name, span ids,
# parent, attributes, and links. The production transport sends the full OTLP
# batch.
class TraceFileCapture
  def initialize(path)
    @path = path
    @lock = Mutex.new
  end

  def deliver(core_spans)
    @lock.synchronize do
      File.open(@path, "a") do |file|
        core_spans.each do |core_span|
          file.puts(JSON.generate({
            "name" => core_span.name,
            "trace_id" => core_span.trace_id,
            "span_id" => core_span.span_id,
            "parent_span_id" => core_span.parent_span_id,
            "attributes" => core_span.attributes,
            "links" => core_span.links
          }))
        end
      end
    end
  end

  def send_encoded(body)
    true
  end
end
