# frozen_string_literal: true

require_relative "../test_helper"
require "active_support/file_update_checker"
require "tmpdir"

class ReActionView::RailtieTest < Minitest::Spec
  class FakeAssets
    attr_accessor :paths, :precompile

    def initialize
      @paths = []
      @precompile = []
    end
  end

  class FakeImportmap
    attr_accessor :paths, :cache_sweepers

    def initialize
      @paths = []
      @cache_sweepers = []
    end
  end

  class FakeConfig
    FakePath = Struct.new(:existent)

    attr_reader :assets, :paths, :file_watcher

    def initialize(importmap: true, view_paths: [])
      @assets = FakeAssets.new
      @paths = { "app/views" => FakePath.new(view_paths) }
      @file_watcher = ActiveSupport::FileUpdateChecker

      return unless importmap

      map = FakeImportmap.new

      define_singleton_method(:importmap) { map }
    end
  end

  class FakeReloader
    attr_reader :callbacks

    def initialize
      @callbacks = []
    end

    def to_run(&block)
      @callbacks << block
    end

    def run!
      @callbacks.each(&:call)
    end
  end

  class FakeMiddleware
    attr_reader :used

    def initialize
      @used = []
    end

    def use(middleware, **options)
      @used << [middleware, options]
    end
  end

  class FakeApp
    attr_reader :config, :middleware, :reloaders, :reloader

    def initialize(importmap: true, view_paths: [])
      @config = FakeConfig.new(importmap: importmap, view_paths: view_paths)
      @middleware = FakeMiddleware.new
      @reloaders = []
      @reloader = FakeReloader.new
    end
  end

  before do
    @previous_debug_mode = ReActionView.config.debug_mode
    @previous_slots = ReActionView.config.slots
    @app = FakeApp.new
  end

  after do
    ReActionView.config.debug_mode = @previous_debug_mode
    ReActionView.config.slots = @previous_slots
  end

  def assets_initializer
    ReActionView::Railtie.initializers.find { |initializer| initializer.name == "reactionview.assets" }
  end

  def run_assets_initializer(env)
    Rails.stub(:env, ActiveSupport::StringInquirer.new(env)) do
      assets_initializer.run(@app)
    end
  end

  def importmap_initializer
    ReActionView::Railtie.initializers.find { |initializer| initializer.name == "reactionview.importmap" }
  end

  def error_page_initializer
    ReActionView::Railtie.initializers.find { |initializer| initializer.name == "reactionview.error_page" }
  end

  def boot_dev_server(embedded)
    require "herb/dev"

    output, = capture_io do
      ::Herb::Dev.stub(:boot, embedded) { ReActionView::Railtie.boot_dev_server }
    end

    output
  end

  def embedded_dev_server(host)
    require "herb/dev"
    require "herb/dev/server"

    ::Herb::Dev::Embedded.new(::Herb::Dev::Server.new(host: host, port: 8593), nil, nil, Process.pid)
  end

  def slots_reloading_initializer
    ReActionView::Railtie.initializers.find { |initializer| initializer.name == "reactionview.slots.reloading" }
  end

  def gem_javascripts_path
    File.join(Gem::Specification.find_by_name("reactionview").gem_dir, "app", "assets", "javascripts")
  end

  def gem_importmap_path
    File.join(Gem::Specification.find_by_name("reactionview").gem_dir, "lib", "reactionview", "importmap.rb")
  end

  test "runs after config initializers so it can see the configured debug_mode" do
    assert_equal :load_config_initializers, assets_initializer.after
  end

  test "installs assets outside development when debug mode is disabled" do
    ReActionView.config.debug_mode = false

    run_assets_initializer("production")

    assert_includes @app.config.assets.paths, gem_javascripts_path
    assert_equal ReActionView::Railtie::PRECOMPILE_ASSETS, @app.config.assets.precompile
  end

  test "installs assets in development when debug mode is left unset" do
    ReActionView.config.debug_mode = nil

    run_assets_initializer("development")

    assert_includes @app.config.assets.paths, gem_javascripts_path
  end

  test "draws its own importmap before the application's" do
    assert_equal "importmap", importmap_initializer.before

    importmap_initializer.run(@app)

    assert_includes @app.config.importmap.paths, gem_importmap_path
    assert_includes @app.config.importmap.cache_sweepers, gem_javascripts_path
  end

  test "stays out of the way without importmap-rails" do
    app = FakeApp.new(importmap: false)

    importmap_initializer.run(app)

    refute_respond_to app.config, :importmap
  end

  test "pins the client runtime as a preloaded module" do
    pins = []
    drawer = Object.new
    drawer.define_singleton_method(:pin) { |name, **options| pins << [name, options] }
    drawer.instance_eval(File.read(gem_importmap_path), gem_importmap_path)

    assert_equal [["reactionview", { to: "reactionview.esm.js", preload: true }]], pins
  end

  test "precompiles the client runtime alongside the dev tools" do
    assert_includes ReActionView::Railtie::PRECOMPILE_ASSETS, "reactionview.esm.js"
    assert_includes ReActionView::Railtie::PRECOMPILE_ASSETS, "reactionview-dev-tools.umd.js"
  end

  test "depends on the gems the dev server loads, so booting one cannot fail on them" do
    gemspec = Gem::Specification.load(File.expand_path("../../reactionview.gemspec", __dir__))
    names = gemspec.runtime_dependencies.map(&:name)

    assert_includes names, "cruise"
    assert_includes names, "websocket"
  end

  test "loads the dev server without reaching for a gem the bundle is missing" do
    require "herb/dev"
    require "herb/dev/server"

    assert defined?(::Herb::Dev::Server)
  end

  test "tells the error page where the dev server is and which project it belongs to" do
    ReActionView.config.stub(:development?, true) { error_page_initializer.run(@app) }

    middleware, options = @app.middleware.used.first

    assert_equal ::Herb::Engine::Runtime::ErrorPage, middleware
    assert_kind_of middleware, middleware.new(->(_env) {}, **options)

    ReActionView.config.stub(:dev_server_url, "ws://192.168.1.20:8592") do
      assert_equal "ws://192.168.1.20:8592", options[:dev_server_url].call
    end

    ReActionView.config.stub(:project_path, "/Users/you/myapp") do
      Rails.stub(:root, Pathname.new("/app")) do
        assert_equal "/app", options[:project_path].call
      end
    end
  end

  test "boots the dev server for Rails.root when project_path points somewhere else" do
    booted = []

    ReActionView.config.stub(:project_path, "/Users/you/myapp") do
      Rails.stub(:root, Pathname.new("/app")) do
        boot_dev_server(lambda do |root, **|
          booted << root

          nil
        end)
      end
    end

    assert_equal ["/app"], booted
  end

  test "compiles for the dev server like the page when project_path points somewhere else" do
    source = "<%# herb:slots client %><%# herb:state (count: 0) %><p><%= count %></p>"
    path = "app/views/users/show.html.erb"
    executor = Object.new

    def executor.wrap
      yield
    end

    ReActionView.config.debug_mode = true

    ReActionView.config.stub(:project_path, "/Users/you/myapp") do
      Rails.stub(:root, Pathname.new("/app")) do
        Rails.stub(:application, Struct.new(:executor).new(executor)) do
          schema = ReActionView::Slots::DevCompiler.new.call(source, path)
          page = ReActionView::Template::Handlers::Herb.compile_for_schema(source, "/app/#{path}")

          assert_equal path, schema.manifest["file"]
          assert_equal page.version, schema.version
        end
      end
    end
  end

  test "prints a localhost address when localhost reaches the dev server" do
    assert_equal "* Herb Dev Server: ws://localhost:8593 (embedded)\n", boot_dev_server(embedded_dev_server("127.0.0.1"))
    assert_equal "* Herb Dev Server: ws://localhost:8593 (embedded)\n", boot_dev_server(embedded_dev_server("0.0.0.0"))
  end

  test "prints the address of a dev server that localhost does not reach" do
    assert_equal "* Herb Dev Server: ws://192.168.1.20:8593 (embedded)\n", boot_dev_server(embedded_dev_server("192.168.1.20"))
  end

  test "resets slot dependencies when erb, herb, or sidecar rb files change under app/views" do
    ReActionView.config.slots = true

    Dir.mktmpdir("reactionview_reloading") do |views_dir|
      app = FakeApp.new(view_paths: [views_dir])
      resets = 0

      ReActionView::Slots.stub(:reset_dependencies!, -> { resets += 1 }) do
        slots_reloading_initializer.run(app)

        assert_equal 1, app.reloaders.size

        app.reloader.run!

        assert_equal 0, resets

        File.write(File.join(views_dir, "notes.txt"), "ignored")
        app.reloader.run!

        assert_equal 0, resets

        nested = File.join(views_dir, "components")
        Dir.mkdir(nested)
        sidecar = File.join(nested, "card.rb")
        past = Time.now - 5
        File.write(sidecar, "class Card; end")
        File.utime(past, past, sidecar)
        app.reloader.run!

        assert_equal 1, resets

        File.write(sidecar, "class Card; def badge; end; end")
        app.reloader.run!

        assert_equal 2, resets

        File.write(File.join(nested, "card.html.herb"), "<div></div>")
        app.reloader.run!

        assert_equal 3, resets

        File.write(File.join(nested, "card.html.erb"), "<div></div>")
        app.reloader.run!

        assert_equal 4, resets

        File.delete(sidecar)
        app.reloader.run!

        assert_equal 5, resets
      end
    end
  end

  test "watches all configured app/views paths and symbol slot modes" do
    ReActionView.config.slots = :client

    Dir.mktmpdir("reactionview_reloading_a") do |views_a|
      Dir.mktmpdir("reactionview_reloading_b") do |views_b|
        app = FakeApp.new(view_paths: [views_a, views_b])
        resets = 0

        ReActionView::Slots.stub(:reset_dependencies!, -> { resets += 1 }) do
          slots_reloading_initializer.run(app)

          File.write(File.join(views_b, "widget.rb"), "class Widget; end")
          app.reloader.run!

          assert_equal 1, resets
        end
      end
    end
  end

  test "skips registering the slot reloader when slots are disabled or no view paths exist" do
    ReActionView.config.slots = false

    Dir.mktmpdir("reactionview_reloading") do |views_dir|
      app = FakeApp.new(view_paths: [views_dir])

      slots_reloading_initializer.run(app)

      assert_empty app.reloaders
      assert_empty app.reloader.callbacks
    end

    ReActionView.config.slots = true
    empty_app = FakeApp.new(view_paths: [])

    slots_reloading_initializer.run(empty_app)

    assert_empty empty_app.reloaders
    assert_empty empty_app.reloader.callbacks
  end
end
