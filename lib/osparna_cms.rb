# frozen_string_literal: true

require_relative "osparna_cms/version"

module OsparnaCms
  class Error < StandardError; end

  # Engines available to mount into a generated app, keyed by the --with flag value.
  # Each entry is a real gem name (path-based in this repo's own Gemfile until these
  # are published) plus the install generator it exposes.
  ENGINES = {
    "try-on" => { gem: "osparna_cms-try_on", generator: "osparna_cms:try_on:install" },
    "booking" => { gem: "osparna_cms-booking", generator: "osparna_cms:booking:install" },
    "commerce" => { gem: "osparna_cms-commerce", generator: "osparna_cms:commerce:install" },
    "auth" => { gem: "osparna_cms-auth", generator: "osparna_cms:auth:install" },
    "posts" => { gem: "osparna_cms-posts", generator: "osparna_cms:posts:install" },
    "pages" => { gem: "osparna_cms-pages", generator: "osparna_cms:pages:install" }
  }.freeze
end

require_relative "osparna_cms/palette"
require_relative "osparna_cms/hosts"
require_relative "osparna_cms/app_generator"
require_relative "osparna_cms/site_spec"
require_relative "osparna_cms/builder"
require_relative "osparna_cms/cli"
