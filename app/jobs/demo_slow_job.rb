# The demo driver's slow job. The sleep is real queue work, so the job trace
# lasts long enough for the trace list to mark it slow. The log row gives the
# agent a slow job it can find by name.
class DemoSlowJob < ActiveJob::Base
  SLEEP_SECONDS = 1.2

  def self.perform(_data)
    sleep(SLEEP_SECONDS)
    Snails.logger.info(
      "demo slow job",
      event: "demo.slow",
      fields: {
        "demo.sleep_ms" => (SLEEP_SECONDS * 1000).to_i
      }
    )
  end
end
