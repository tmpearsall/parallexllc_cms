# frozen_string_literal: true

module OsparnaCms
  module Auth
    # isolate_namespace keeps this engine's routes/models under OsparnaCms::Auth:: and
    # (via table_name_prefix) its own osparna_cms_auth_* tables. Not public registration --
    # this is the SITE'S OWN operator signing in (one admin, or a small team), seeded at
    # generation time from --admin-email, not a signup form anyone can reach.
    class Engine < ::Rails::Engine
      isolate_namespace OsparnaCms::Auth

      config.generators do |g|
        g.test_framework :rspec
      end
    end
  end
end
