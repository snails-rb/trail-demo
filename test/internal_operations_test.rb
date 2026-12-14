require_relative "support/test_helper"

# The internal-operation catalog is shared by the trace policy, the log sink,
# and the trace API. These cases pin the controller/action identity, the route
# table derivation, and the table match rule so one consumer cannot drift.
if Snails::Harness.file_selected?
  class InternalOperationsTest < Snails::Harness::IntegrationTest
    # Trace spans and request logs carry the same controller/action identity.
    test "matches internal controller actions" do
      assert_equal(true, InternalOperations.internal_request?("Snails::HealthController", "show"))
      assert_equal(true, InternalOperations.internal_request?("Snails::HealthController", :show))
      assert_equal(true, InternalOperations.internal_request?("TracesController", "index"))
      assert_equal(false, InternalOperations.internal_request?("TracesController", "create"))
      assert_equal(true, InternalOperations.internal_request?("SessionsController", "destroy"))
    end

    # The message controllers are demo work; the conversation controllers
    # remain internal for polling and creation.
    test "keeps the message actions out of the internal requests" do
      assert_equal(true, InternalOperations.internal_request?("Chat::ConversationsController", "show"))
      assert_equal(false, InternalOperations.internal_request?("Chat::MessagesController", "create"))
      assert_equal(false, InternalOperations.internal_request?("MockAgent::MessagesController", "create"))
    end

    # Stored root names come from routes_for; a route path change should not
    # need a second list here.
    test "derives stored root names from the route table" do
      names = InternalOperations.root_names
      assert_equal(true, names.include?("GET /up"))
      assert_equal(true, names.include?("GET /traces"))
      assert_equal(true, names.include?("HEAD /traces"))
      assert_equal(true, names.include?("POST /v1/traces"))
      assert_equal(false, names.include?("POST /traces"))
      assert_equal(false, names.include?("POST /v1/chat/conversations/:id/messages"))
    end

    # Every policy entry must resolve to at least one route; a renamed action
    # or a typo fails here instead of silently dropping a stored root name.
    test "maps every internal controller action to a route" do
      InternalOperations::INTERNAL_CONTROLLER_ACTIONS.each do |controller_name, actions|
        actions.each do |action|
          assert_equal(true, Snails::Main.routes_for(controller: controller_name, action: action).length > 0)
        end
      end
    end

    # A table summary matches at the exact name or at a suffix; a longer table
    # name is not internal.
    test "matches internal table queries by exact name or suffix" do
      assert_equal(true, InternalOperations.internal_table_query?("log_records"))
      assert_equal(true, InternalOperations.internal_table_query?("SELECT log_records"))
      assert_equal(true, InternalOperations.internal_table_query?("SELECT \"log_records\""))
      assert_equal(false, InternalOperations.internal_table_query?("SELECT log_records_backup"))
    end

    # The stored-root check uses the same table rule as the policy.
    test "matches internal roots with the shared table rule" do
      assert_equal(true, InternalOperations.internal_root?("GET /up"))
      assert_equal(true, InternalOperations.internal_root?("Snails::TraceDeliveryJob process"))
      assert_equal(false, InternalOperations.internal_root?("CountTraceSpansJob process"))
      assert_equal(true, InternalOperations.internal_root?("SELECT log_records"))
      assert_equal(false, InternalOperations.internal_root?("SELECT log_records_backup"))
    end
  end
end
