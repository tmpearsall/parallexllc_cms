# frozen_string_literal: true

module ParallexCms
  module TryOn
    # isolate_namespace keeps this engine's routes/helpers/models under the
    # ParallexCms::TryOn:: namespace, and (via table_name_prefix below) its own
    # parallex_cms_try_on_* tables -- so mounting this into a host app can never
    # collide with the host's own `items` or `generations` tables.
    class Engine < ::Rails::Engine
      isolate_namespace ParallexCms::TryOn

      config.generators do |g|
        g.test_framework :rspec
      end
    end
  end
end
