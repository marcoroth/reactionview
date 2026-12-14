# frozen_string_literal: true

require_relative "../test_helper"
require "json"
require "open3"
require "rbconfig"

class ReActionView::DependencyTrackerTest < Minitest::Spec
  def application_result(intercept:, tracker:)
    fixture = File.expand_path "../fixtures/dependency_tracker/application.rb", __dir__
    output, error, status = Open3.capture3(
      { "INTERCEPT_ERB" => intercept.to_s, "RENDER_TRACKER" => tracker.to_s },
      RbConfig.ruby, fixture
    )
    assert status.success?, error

    JSON.parse output
  end

  [:regex, :ruby].each do |tracker|
    test "#{tracker} tracker discovers dependencies for both registered handlers" do
      skip "Rails does not support selecting a render tracker" if tracker == :ruby && !ActionView.respond_to?(:render_tracker)

      result = application_result(intercept: true, tracker:)
      dependencies = tracker == :ruby ? ["users/card"] : ["users/card", "users/ignored"]

      assert_equal "ReActionView::Template::Handlers::ERB", result.fetch("erb_handler")
      assert_equal dependencies, result.fetch("erb_dependencies")
      assert_equal dependencies, result.fetch("herb_dependencies")
    end
  end

  test "retains Rails ERB handling and its dependency tracker when interception is disabled" do
    result = application_result intercept: false, tracker: :regex

    assert_match /ActionView::Template::Handlers::ERB/, result.fetch("erb_handler")
    assert_equal ["users/card", "users/ignored"], result.fetch("erb_dependencies")
    assert_equal ["users/card", "users/ignored"], result.fetch("herb_dependencies")
  end
end
