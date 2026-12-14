# frozen_string_literal: true

require "bundler/setup"
require "rails"
require "action_controller/railtie"
require "action_view/railtie"
require "reactionview"
require "json"

class DependencyTrackerApplication < Rails::Application
  config.root = __dir__
  config.eager_load = false
  config.action_view.render_tracker = ENV.fetch("RENDER_TRACKER").to_sym if ActionView.respond_to? :render_tracker
end

ReActionView.config.intercept_erb = ENV.fetch("INTERCEPT_ERB") == "true"

Rails.application.initialize!

finder = ActionView::LookupContext.new [File.join(__dir__, "views")]

puts JSON.generate(
  erb_handler: ActionView::Template.registered_template_handler(:erb).to_s,
  erb_dependencies: ActionView::Digestor.tree("users/erb_page", finder).children.map(&:name),
  herb_dependencies: ActionView::Digestor.tree("users/herb_page", finder).children.map(&:name)
)
