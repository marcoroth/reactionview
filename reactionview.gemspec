# frozen_string_literal: true

require_relative "lib/reactionview/version"

Gem::Specification.new do |spec|
  spec.name = "reactionview"
  spec.version = ReActionView::VERSION
  spec.authors = ["Marco Roth"]
  spec.email = ["marco.roth@intergga.ch"]
  spec.license = "MIT"

  spec.summary = "Reactive views for the HTML+ERB you already have."
  spec.description = "You get what a client-side framework gives you, without adopting one."
  spec.homepage = "https://reactionview.dev"
  spec.required_ruby_version = ">= 3.3.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/marcoroth/reactionview"
  spec.metadata["changelog_uri"] = "https://github.com/marcoroth/reactionview/releases"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir[
    "reactionview.gemspec",
    "LICENSE.txt",
    "Rakefile",
    "README.md",
    "app/**/*.rb",
    "app/assets/javascripts/**/*.{js,js.map}",
    "exe/*",
    "sig/**/*.rbs",
    "lib/**/*.{rb,tt,rake}"
  ]

  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "actionview", ">= 7.0"
  spec.add_dependency "cruise", ">= 0.5.1"
  spec.add_dependency "herb", ">= 0.12.0"
  spec.add_dependency "websocket", "~> 1.2"
  spec.add_dependency "yerba", ">= 0.11.0"
end
