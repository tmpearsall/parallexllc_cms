# frozen_string_literal: true

module OsparnaCms
  module TryOn
    # isolate_namespace keeps this engine's routes/helpers/models under the
    # OsparnaCms::TryOn:: namespace, and (via table_name_prefix below) its own
    # osparna_cms_try_on_* tables -- so mounting this into a host app can never
    # collide with the host's own `items` or `generations` tables.
    class Engine < ::Rails::Engine
      isolate_namespace OsparnaCms::TryOn

      config.generators do |g|
        g.test_framework :rspec
      end
    end
  end
end
