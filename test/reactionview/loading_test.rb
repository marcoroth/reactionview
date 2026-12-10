# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

class ReActionViewLoadingTest < Minitest::Test
  def assert_loads(source)
    lib = File.expand_path("../../lib", __dir__)
    Dir.mktmpdir("reactionview-loading") do |dir|
      output, status = Open3.capture2e(RbConfig.ruby, "-I#{lib}", "-e", source, chdir: dir)
      assert status.success?, output
    end
  end

  def test_loads_without_preloading_action_view
    assert_loads <<~RUBY
      require "reactionview"
      abort "resolver unavailable" unless ReActionView::Slots::Resolver < ActionView::FileSystemResolver
    RUBY
  end

  def test_registers_handler_when_rails_loads_action_view
    assert_rails_handler(preload_action_view: false)
  end

  def test_registers_handler_when_action_view_is_already_loaded
    assert_rails_handler(preload_action_view: true)
  end

  private

  def assert_rails_handler(preload_action_view:)
    assert_loads <<~RUBY
      require "rails"
      require "action_controller/railtie"
      ActionView::Base if #{preload_action_view}
      require "reactionview"
      ReActionView.config.instrumentation.enabled = false
      ReActionView.config.slots = :client

      class LoadingTestApp < Rails::Application
        config.root = Dir.pwd
        config.eager_load = false
        config.secret_key_base = "test-secret"
      end

      LoadingTestApp.initialize!
      ActionView::Base
      ActionController::Base
      abort "handler not registered" unless ActionView::Template.registered_template_handler(:herb) == ReActionView::Template::Handlers::Herb
      abort "view helper not included" unless ActionView::Base < ReActionView::Slots::StateOverridesHelper
      abort "controller rendering not installed" unless ActionController::Base < ReActionView::Slots::Rendering
    RUBY
  end
end
