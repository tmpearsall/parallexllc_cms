# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Pages
    module Generators
      # `bin/rails generate parallex_cms:pages:upgrade` -- for a site installed with an older version of
      # the pages engine. It copies the migrations for columns added since, then you run
      # `bin/rails db:migrate`. A new install does not need it.
      class UpgradeGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          {
            "add_parent_to_pages" => "add_parent_to_parallex_cms_pages_pages",
            "add_seo_media_and_redirects" => "add_seo_media_and_redirects_to_parallex_cms_pages"
          }.each do |template, file|
            migration_template "#{template}.rb.tt", "db/migrate/#{file}.rb"
          end
        end

        # The media library keeps files with Active Storage.
        def ensure_active_storage
          rails_command "active_storage:install" if Dir.glob("db/migrate/*active_storage*").empty?
        end

        def print_post_upgrade
          say "\nNow run: bin/rails db:migrate", :green
        end
      end
    end
  end
end
