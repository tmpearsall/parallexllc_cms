# frozen_string_literal: true

module ParallexCms
  module Booking
    # isolate_namespace keeps this engine's routes/helpers/models under the
    # ParallexCms::Booking:: namespace and (via table_name_prefix below) its own
    # parallex_cms_booking_* tables -- mounting this into a host app can never collide
    # with the host's own `services` or `appointments` tables.
    class Engine < ::Rails::Engine
      isolate_namespace ParallexCms::Booking

      config.generators do |g|
        g.test_framework :rspec
      end
    end
  end
end
