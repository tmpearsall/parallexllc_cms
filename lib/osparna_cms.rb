# frozen_string_literal: true

require_relative "osparna_cms/version"

module OsparnaCms
  class Error < StandardError; end

  # Engines available to mount into a generated app, keyed by the --with flag value.
  # Each entry is a real gem name (path-based in this repo's own Gemfile until these
  # are published) plus the install generator it exposes.
  ENGINES = {
    "try-on" => { gem: "osparna_cms-try_on", generator: "osparna_cms:try_on:install" },
    "booking" => { gem: "osparna_cms-booking", generator: "osparna_cms:booking:install" }
    # "stripe" => { gem: "osparna_cms-stripe", generator: "osparna_cms:stripe:install" }
    # "pages"  => { gem: "osparna_cms-pages",  generator: "osparna_cms:pages:install" }
  }.freeze
end

require_relative "osparna_cms/app_generator"
require_relative "osparna_cms/cli"
