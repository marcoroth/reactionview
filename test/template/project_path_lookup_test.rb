# frozen_string_literal: true

require_relative "../test_helper"

require "action_controller"
require "fileutils"
require "tmpdir"

class ReActionView::ProjectPathLookupTest < Minitest::Spec
  EDITOR_PATH = "/Users/you/myapp"

  PANEL = <<~ERB
    <%# herb:slots client %>
    <%# herb:state (open: false) %>
    <em><%= open %></em>
  ERB

  before do
    @directory = File.realpath(Dir.mktmpdir("rv_project_path"))
    @root = File.join(@directory, "app")
    @app_views = File.join(@root, "app", "views")
    @gem_views = File.join(@directory, "gems", "widgets", "app", "views")

    write(@app_views, "pages/index.html.erb", %(<h1><%= @title %></h1>\n<%= render "shared/card", title: @title %>\n))
    write(@app_views, "pages/_item.html.erb", "<i>item</i>")
    write(@app_views, "shared/_card.html.erb", "<b><%= title %></b>")
    write(@app_views, "shared/_panel.html.erb", PANEL)
    write(@gem_views, "widgets/_panel.html.erb", PANEL)

    @previous_slots = ReActionView.config.slots
    @previous_intercept_erb = ReActionView.config.intercept_erb
    @previous_debug_mode = ReActionView.config.debug_mode
    @previous_view_paths = ActionController::Base.view_paths

    ReActionView.config.slots = true
    ReActionView.config.intercept_erb = true
    ReActionView.config.debug_mode = false
    ActionController::Base.view_paths = [@app_views, @gem_views]
    ActionView::Template.register_template_handler :erb, ReActionView::Template::Handlers::ERB

    reset!
  end

  after do
    ReActionView.config.slots = @previous_slots
    ReActionView.config.intercept_erb = @previous_intercept_erb
    ReActionView.config.debug_mode = @previous_debug_mode
    ReActionView.config.project_path = nil
    ActionController::Base.view_paths = @previous_view_paths
    ActionView::Template.register_template_handler :erb, ActionView::Template::Handlers::ERB

    reset!
    FileUtils.rm_rf(@directory)
  end

  def reset!
    ReActionView::Slots.reset_dependencies!
    ReActionView::Template::Dependencies.reset!
    ReActionView::Template::PartialResolver.reset!
  end

  def write(root, relative, source)
    path = File.join(root, relative)

    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, source)
  end

  def with_project_path(project_path, &)
    ReActionView.config.project_path = project_path

    Rails.stub(:root, Pathname.new(@root), &)
  end

  def render_with_state(partial)
    write(@app_views, "pages/bound.html.erb", <<~ERB)
      <%# herb:slots client %>
      <%# herb:state (open: true) %>
      <p><%= open %></p>
      <%= render "#{partial}", state: { open: open } %>
    ERB

    lookup = ActionView::LookupContext.new([@app_views, @gem_views])
    view = ActionView::Base.with_empty_template_cache.new(lookup, {}, nil)
    view.extend(ReActionView::Slots::StateOverridesHelper)

    view.render(template: "pages/bound")
  end

  [nil, EDITOR_PATH].each do |project_path|
    describe "with project_path set to #{project_path.inspect}" do
      test "slot dependencies reach into partials" do
        with_project_path(project_path) do
          payload = ReActionView::Slots.dependencies.payload(File.join(@app_views, "pages", "index.html.erb"))
          files = payload["state"]["@title"].map { |slot| slot["file"] }

          assert_equal ["app/views/pages/index.html.erb", "app/views/shared/_card.html.erb"], files
        end
      end

      test "a partial of the application receives the state its caller binds" do
        with_project_path(project_path) do
          assert_match(%r{<em[^>]*>true</em>}, render_with_state("shared/panel"))
        end
      end

      test "a partial of a gem receives the state its caller binds" do
        with_project_path(project_path) do
          assert_match(%r{<em[^>]*>true</em>}, render_with_state("widgets/panel"))
        end
      end

      test "a partial named without a directory resolves beside the calling template" do
        with_project_path(project_path) do
          caller_path = File.join(ReActionView.config.project_path, "app", "views", "pages", "index.html.erb")
          resolved = ReActionView::Template::PartialResolver.new.resolve("item", from: caller_path)

          assert_equal File.join(@app_views, "pages", "_item.html.erb"), resolved&.path.to_s
          assert_equal "app/views/pages/_item.html.erb", resolved.identifier
        end
      end
    end
  end

  test "a project_path with a trailing slash finds the same partial" do
    with_project_path("#{EDITOR_PATH}/") do
      resolved = ReActionView::Template::PartialResolver.new.resolve("item", from: "#{EDITOR_PATH}/app/views/pages/index.html.erb")

      assert_equal "app/views/pages/_item.html.erb", resolved&.identifier
    end
  end
end
