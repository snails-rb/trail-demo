# The shared base for ingest controllers. The modules supply the token
# filter, the body envelope, and the rejection response; the filters are
# registered here so every ingest controller inherits them.
module Ingest
  class BaseController < ApplicationController
    include IngestRejection
    include BearerAuth
    include OtlpRequestBody
    include ProxiedRequestGuard

    before_action :reject_proxied_ingest!
    before_action :authenticate_bearer!
    before_action :parse_body

    private

    # The public proxy adds X-Forwarded-* headers. The app's own loopback
    # sender and the development/test seed bypass it. When the deployment flag
    # is on, a proxied request is answered with an empty 404 before auth; this
    # keeps external OTLP ingest closed at the app even if a proxy rule is
    # missed.
    def reject_proxied_ingest!
      return unless Snails.app.ingest_loopback_only?

      reject_proxied_request!(with_body: false)
    end
  end
end
