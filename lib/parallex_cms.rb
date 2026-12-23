# frozen_string_literal: true

require_relative "parallex_cms/version"

module ParallexCms
  class Error < StandardError; end

  # Engines available to mount into a generated app, keyed by the --with flag value.
  # Each entry is a real gem name (path-based in this repo's own Gemfile until these
  # are published) plus the install generator it exposes.
  ENGINES = {
    "try-on" => { gem: "parallex_cms-try_on", generator: "parallex_cms:try_on:install" },
    "booking" => { gem: "parallex_cms-booking", generator: "parallex_cms:booking:install" },
    "commerce" => { gem: "parallex_cms-commerce", generator: "parallex_cms:commerce:install" },
    "auth" => { gem: "parallex_cms-auth", generator: "parallex_cms:auth:install" },
    "posts" => { gem: "parallex_cms-posts", generator: "parallex_cms:posts:install" },
    "pages" => { gem: "parallex_cms-pages", generator: "parallex_cms:pages:install" }
  }.freeze
end

require_relative "parallex_cms/palette"
require_relative "parallex_cms/databases"
require_relative "parallex_cms/hosts"
require_relative "parallex_cms/app_generator"
require_relative "parallex_cms/site_spec"
require_relative "parallex_cms/builder"
require_relative "parallex_cms/local_app"
require_relative "parallex_cms/local_server"
require_relative "parallex_cms/cli"
