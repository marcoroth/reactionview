# frozen_string_literal: true

require_relative "../test_helper"
require "action_controller"
require "fileutils"
require "tmpdir"

class ReActionView::EditorProjectPathTest < Minitest::Spec
  HOST_PATH = "/Users/you/myapp"

  FakeExecutor = Struct.new(:calls) do
    def wrap
      yield
    end
  end

  around do |work|
    Dir.mktmpdir("rv_editor_project_path") do |root|
      @root = File.realpath(root)
      @views = File.join(@root, "app", "views")

      FileUtils.mkdir_p(File.join(@views, "shared"))
      File.write(File.join(@views, "shared", "_album_card.html.erb"), "<p>card</p>")

      Rails.stub(:root, Pathname.new(@root)) { work.call }
    end
  end

  before do
    ReActionView.config.editor_project_path = HOST_PATH
    ReActionView::Slots.reset_dependencies!
    ReActionView::Template::PartialResolver.reset!
  end

  after do
    ReActionView.config.editor_project_path = nil
    ReActionView::Slots.reset_dependencies!
    ReActionView::Template::PartialResolver.reset!
  end

  test "the dev server boots from Rails.root when editor links point at a host path" do
    require "herb/dev"

    booted = []
    boot = lambda do |root, **|
      booted << File.realpath(File.expand_path(root))

      nil
    end

    ::Herb::Dev.stub(:boot, boot) do
      capture_io { ReActionView::Railtie.boot_dev_server(view_paths: [@views]) }
    end

    assert_equal [@root], booted
  end

  test "slot dependencies read templates from Rails.root when editor links point at a host path" do
    dependencies = ReActionView::Slots.dependencies

    assert_equal Pathname.new(@root), dependencies.instance_variable_get(:@project_path)
  end

  test "partials resolve against Rails.root when editor links point at a host path" do
    skip "needs a Herb that resolves partials through a resolver" unless defined?(::Herb::Analysis::PartialResolver)

    resolved = ReActionView::Template::PartialResolver.new(view_paths: ["#{@views}/"]).resolve("shared/album_card")

    assert_equal File.join(@views, "shared", "_album_card.html.erb"), resolved.path.to_s
    assert_equal "app/views/shared/_album_card.html.erb", resolved.identifier
  end

  test "the dev compiler expands template paths from Rails.root when editor links point at a host path" do
    compiled = []
    application = Struct.new(:executor).new(FakeExecutor.new)
    compile = ->(_source, path) { compiled << path }

    Rails.stub(:application, application) do
      ReActionView::Template::Handlers::Herb.stub(:compile_for_schema, compile) do
        ReActionView::Slots::DevCompiler.new.call("<p></p>", "app/views/shared/_album_card.html.erb")
      end
    end

    assert_equal [File.join(@views, "shared", "_album_card.html.erb")], compiled
  end
end
