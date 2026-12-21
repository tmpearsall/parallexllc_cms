# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Auth
    module Generators
      # `bin/rails generate parallex_cms:auth:upgrade` -- for a site installed with an older version of
      # this engine. Copies the migrations for columns added since; then run `bin/rails db:migrate`.
      class UpgradeGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "add_role_to_users.rb.tt", "db/migrate/add_role_to_parallex_cms_auth_users.rb"
        end

        def print_post_upgrade
          say "\nNow run: bin/rails db:migrate", :green
        end
      end
    end
  end
end
