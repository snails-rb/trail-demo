# The demo traffic trigger. The driver runs on its own schedule; this
# session-protected route lets the UI or an operator run one cycle now.
class DemoTrafficController < ApplicationController
  include SessionAuth

  before_action :authenticate_session!
  before_action :reject_cross_origin_write!

  def create
    ActiveJob.enqueue(DemoTrafficJob)
    render(json: { job: "queued" }, status: :accepted)
  end
end
