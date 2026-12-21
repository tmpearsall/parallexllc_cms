# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module OsparnaCms
  module Pages
    module Generators
      # `bin/rails generate osparna_cms:pages:install` -- run automatically by OsparnaCms::AppGenerator for
      # --with pages, and runnable by hand against any app. Mount it last so it only answers addresses
      # nothing else uses.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "create_pages.rb.tt", "db/migrate/create_osparna_cms_pages_pages.rb"
        end

        def mount_engine_route
          # Not `route`: that puts new lines at the top of the file, and this must stay at the bottom so every
          # other mount (added before or after) is tried first.
          inject_into_file "config/routes.rb", "  mount OsparnaCms::Pages::Engine => \"/\"\n", before: /^end\s*\z/
        end

        def add_menu_to_layout
          layout = "app/views/layouts/application.html.erb"
          return unless File.exist?(File.join(destination_root, layout))

          inject_into_file layout, "    <%= osparna_pages_menu %>\n", before: /^\s*<%= yield %>/
        end

        def print_post_install
          say "\nosparna_cms-pages installed.", :green
          say "  1. Run migrations: bin/rails db:migrate"
          say "  2. Needs osparna_cms-auth for the editing screens (without it they stay closed)."
          say "  3. Write pages at /manage/pages. Turn the coming-soon announcement on or off at /manage/settings.\n\n"
        end
      end
    end
  end
end
