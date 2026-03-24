require_relative "boot"
require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_dispatch/railtie"

# Require the gems listed in Gemfile
Bundler.require(*Rails.groups)

module TicketingApi
  class Application < Rails::Application
    config.load_defaults 7.2

    # API-only mode
    config.api_only = true

    # Timezone
    config.time_zone = "UTC"

    # Autoload paths
    config.autoload_paths += %W[#{config.root}/lib]

    # CORS configuration handled in initializer
  end
end
