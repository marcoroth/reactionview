# frozen_string_literal: true

require_relative "../../test_helper"

require "action_controller"

class ReActionView::DevToolsMarkupTest < Minitest::Spec
  RAILS_ROOT = "/app"
  LAYOUT = "/app/app/views/layouts/application.html.erb"
  MAILER_LAYOUT = "/app/app/views/layouts/mailer.html.erb"
  VIEW = "/app/app/views/users/show.html.erb"

  SOURCE = %(<html><head></head><body></body></html>)

  DISMISS_HINT = "data-herb-dismiss-hint"

  before do
    @previous_debug_mode = ReActionView.config.debug_mode
  end

  after do
    ReActionView.config.debug_mode = @previous_debug_mode
    ReActionView.config.validation_mode = nil
  end

  def compile(identifier: LAYOUT, virtual_path: "layouts/application")
    template = ActionView::Template.new(
      SOURCE,
      identifier,
      ReActionView::Template::Handlers::Herb,
      virtual_path: virtual_path,
      format: :html,
      locals: []
    )

    Rails.stub(:root, Pathname.new(RAILS_ROOT)) do
      ReActionView::Template::Handlers::Herb.call(template, SOURCE)
    end
  end

  test "does not emit the dismiss hint when debug mode is off" do
    ReActionView.config.debug_mode = false
    ReActionView.config.validation_mode = :overlay

    refute_includes compile, DISMISS_HINT
  end

  test "does not emit the dismiss hint in mailer layouts when debug mode is off" do
    ReActionView.config.debug_mode = false
    ReActionView.config.validation_mode = :overlay

    refute_includes compile(identifier: MAILER_LAYOUT, virtual_path: "layouts/mailer"), DISMISS_HINT
  end

  test "emits nothing at all into the head when debug mode is off" do
    ReActionView.config.debug_mode = false
    ReActionView.config.validation_mode = :overlay

    compiled = compile

    refute_includes compiled, "herb-debug-mode"
    refute_includes compiled, "reactionview-dev-tools"
    refute_includes compiled, DISMISS_HINT
  end

  test "emits the dismiss hint when debug mode is on and validation mode is :overlay" do
    ReActionView.config.debug_mode = true
    ReActionView.config.validation_mode = :overlay

    compiled = compile

    assert_includes compiled, DISMISS_HINT
    assert_includes compiled, "herb-debug-mode"
  end

  test "does not emit the dismiss hint when validation mode is not :overlay" do
    ReActionView.config.debug_mode = true
    ReActionView.config.validation_mode = :none

    compiled = compile

    refute_includes compiled, DISMISS_HINT
    assert_includes compiled, "herb-debug-mode"
  end

  test "emits nothing for templates that are not layouts" do
    ReActionView.config.debug_mode = true
    ReActionView.config.validation_mode = :overlay

    compiled = compile(identifier: VIEW, virtual_path: "users/show")

    refute_includes compiled, DISMISS_HINT
    refute_includes compiled, "herb-debug-mode"
  end

  test "names the dev server URL after the port when debug mode is on" do
    ReActionView.config.debug_mode = true

    compiled = compile_with_dev_server(port: 8592, url: "ws://192.168.1.20:8592")

    assert_markup compiled, %(<meta name="herb-dev-server-port" content="8592">\n<meta name="herb-dev-server-url" content="ws://192.168.1.20:8592">)
  end

  test "names the dev server URL after the port when only slots are on" do
    compiled = with_slots_only { compile_with_dev_server(port: 8592, url: "ws://192.168.1.20:8592") }

    refute_includes compiled, "herb-debug-mode"
    assert_markup compiled, %(<meta name="herb-dev-server-port" content="8592">\n<meta name="herb-dev-server-url" content="ws://192.168.1.20:8592">)
  end

  test "does not name a dev server URL when there is none" do
    ReActionView.config.debug_mode = true

    [nil, ""].each do |url|
      compiled = compile_with_dev_server(port: 8592, url: url)

      assert_includes compiled, "herb-dev-server-port"
      refute_includes compiled, "herb-dev-server-url"
    end
  end

  test "does not name a dev server URL when there is none and only slots are on" do
    compiled = with_slots_only { compile_with_dev_server(port: 8592, url: nil) }

    assert_includes compiled, "herb-dev-server-port"
    refute_includes compiled, "herb-dev-server-url"
  end

  test "escapes the dev server URL" do
    ReActionView.config.debug_mode = true

    compiled = compile_with_dev_server(port: nil, url: %(wss://dev.example.com/?a=1&b="><script>))

    assert_markup compiled, %(<meta name="herb-dev-server-url" content="wss://dev.example.com/?a=1&amp;b=&quot;&gt;&lt;script&gt;">)
  end

  private

  def assert_markup(compiled, markup)
    assert_includes compiled, markup.dump[1...-1]
  end

  def compile_with_dev_server(port:, url:)
    ReActionView.config.stub(:dev_server_port, port) do
      ReActionView.config.stub(:dev_server_url, url) { compile }
    end
  end

  def with_slots_only(&)
    previous_slots = ReActionView.config.slots

    ReActionView.config.debug_mode = false
    ReActionView.config.slots = true
    ReActionView.config.stub(:development?, true, &)
  ensure
    ReActionView.config.slots = previous_slots
  end
end
