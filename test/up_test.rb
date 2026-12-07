# /up smoke — the snails app contract: GET /up answers 200.
#
# Cases run against a live server (`APP_BASE_URL`), one fresh instance each.
# Put app cases beside this file; in a bundle process only the selected file's
# class is defined (`Snails::Harness.file_selected?`).
require_relative "support/test_helper"

if Snails::Harness.file_selected?
  class UpSmokeTest < Snails::Harness::IntegrationTest
    test "GET /up returns 200" do
      get("/up")
      assert_response(:ok)
      body = @response.parsed_body
      assert_equal("ok", body["status"])
      assert_equal(true, body["demo"].is_a?(Hash))
    end

    # The app is API-only: an unknown path answers the app's own JSON error,
    # not an HTML page.
    test "an unknown route answers a JSON 404" do
      get("/no-such-route")
      assert_response(:not_found)
      assert_equal("not_found", @response.parsed_body["error"])
    end
  end
end
