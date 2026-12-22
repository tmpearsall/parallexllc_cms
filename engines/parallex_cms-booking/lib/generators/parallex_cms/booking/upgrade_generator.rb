# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Booking
    module Generators
      # `bin/rails generate parallex_cms:booking:upgrade` -- for a site installed before visit requests
      # existed. It copies the migration, then you run `bin/rails db:migrate`.
      class UpgradeGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "create_visit_requests.rb.tt", "db/migrate/create_parallex_cms_booking_visit_requests.rb"
        end

        def print_post_upgrade
          say "\nNow run: bin/rails db:migrate", :green
        end
      end
    end
  end
end
