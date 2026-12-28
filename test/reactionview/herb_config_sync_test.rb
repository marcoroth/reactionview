# frozen_string_literal: true

require_relative "../test_helper"
require "tmpdir"

class ReActionView::HerbConfigSyncTest < Minitest::Spec
  RUBY = RUBY_VERSION[/\A\d+\.\d+/]

  before do
    begin
      require "herb/configuration/sync"
    rescue LoadError
      skip "The installed Herb version has no `Herb::Configuration::Sync`"
    end

    @root = File.realpath(Dir.mktmpdir)
    FileUtils.mkdir_p(File.join(@root, "config"))
    File.write(File.join(@root, "config/application.rb"), "class Application < Rails::Application\nend\n")
  end

  after do
    FileUtils.rm_rf(@root) if @root
  end

  def config_path
    File.join(@root, ".herb.yml")
  end

  def boot(env = "development")
    initializer = ReActionView::Railtie.initializers.find { |candidate| candidate.name == "reactionview.herb_config" }

    _, error = capture_io do
      Rails.stub(:env, ActiveSupport::StringInquirer.new(env)) do
        Rails.stub(:root, Pathname.new(@root)) { initializer.bind(ReActionView::Railtie.instance).run }
      end
    end

    error
  end

  test "adds missing settings and updates an outdated Ruby version" do
    File.write(config_path, "# ours\nversion: #{Herb::VERSION}\nparser:\n  ruby_version: \"9.9\"\n")

    assert_equal "[ReActionView] Updated #{config_path} (framework: actionview, parser.ruby_version: #{RUBY})\n", boot
    assert_equal "# ours\nversion: #{Herb::VERSION}\nframework: actionview\nparser:\n  ruby_version: \"#{RUBY}\"\n", File.read(config_path)
    assert_equal "", boot
  end

  test "asks to run the upgrade instead of changing an older version" do
    File.write(config_path, "version: 0.1.0\nframework: actionview\nparser:\n  ruby_version: \"#{RUBY}\"\n")
    before = File.read(config_path)

    assert_equal "[ReActionView] #{config_path}: version is 0.1.0, but Herb #{Herb::VERSION} is installed. Run `bundle exec herb upgrade` to upgrade.\n", boot
    assert_equal before, File.read(config_path)
  end

  test "leaves the project alone outside of development" do
    assert_equal ["", ""], [boot("test"), boot("production")]
    refute_path_exists config_path
  end

  test "still boots when the file cannot be updated" do
    File.write(config_path, "parser: { erb_openers: [graphql] }\n")

    assert_match(/\A\[ReActionView\] Could not sync the Herb configuration: .+ by hand\.\n\z/, boot)
    assert_equal "parser: { erb_openers: [graphql] }\n", File.read(config_path)
  end
end
