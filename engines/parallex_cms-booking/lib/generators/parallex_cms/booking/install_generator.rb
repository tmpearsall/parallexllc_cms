# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Booking
    module Generators
      # `bin/rails generate parallex_cms:booking:install` -- run automatically by
      # ParallexCms::AppGenerator when a new app is generated with --with booking, but
      # also runnable directly against any existing Rails app.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "create_services.rb.tt", "db/migrate/create_parallex_cms_booking_services.rb"
          migration_template "create_availability_rules.rb.tt", "db/migrate/create_parallex_cms_booking_availability_rules.rb"
          migration_template "create_appointments.rb.tt", "db/migrate/create_parallex_cms_booking_appointments.rb"
        end

        def mount_engine_route
          route 'mount ParallexCms::Booking::Engine => "/booking"'
        end

        def print_post_install
          say "\nparallex_cms-booking installed.", :green
          say "  1. Run migrations: bin/rails db:migrate"
          say "  2. Add a service and weekly hours via the Rails console or a seed:"
          say "       svc = ParallexCms::Booking::Service.create!(name: \"...\", duration_minutes: 60)"
          say "       ParallexCms::Booking::AvailabilityRule.create!(day_of_week: 2, start_time: \"10:00\", end_time: \"18:00\")"
          say "  3. Visit /booking\n\n"
        end
      end
    end
  end
end
