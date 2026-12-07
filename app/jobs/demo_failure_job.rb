# The demo driver's failed job. The queue writes the job.failed record and the
# error trace; the agent can find the failure by job name.
class DemoFailureJob < ActiveJob::Base
  def self.perform(_data)
    raise "demo failure"
  end
end
