# frozen_string_literal: true

require_relative "test_helper"
require "open3"
require "rbconfig"

class TestReActionView < Minitest::Spec
  test "has version number" do
    refute_nil ::ReActionView::VERSION
  end

  test "loads without the caller requiring Action View first" do
    lib = File.expand_path("../lib", __dir__)
    _stdout, stderr, status = Open3.capture3(
      RbConfig.ruby, "-I", lib, "-e", 'require "reactionview"'
    )

    assert status.success?, stderr
  end
end
