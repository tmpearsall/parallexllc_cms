# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Pages
    module Generators
      # `bin/rails generate parallex_cms:pages:install` -- run automatically by ParallexCms::AppGenerator for
      # --with pages, and runnable by hand against any app. Mount it last so it only answers addresses
      # nothing else uses.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        class_option :coming_soon, type: :boolean, default: false,
          desc: "Start with the coming-soon announcement switched on (set when the database is first seeded)."

        def copy_migrations
          migration_template "create_pages.rb.tt", "db/migrate/create_parallex_cms_pages_pages.rb"
          migration_template "add_business_details.rb.tt", "db/migrate/add_business_details_to_parallex_cms_pages.rb"
          migration_template "add_identity.rb.tt", "db/migrate/add_identity_to_parallex_cms_pages.rb"
          migration_template "add_menu_links.rb.tt", "db/migrate/add_menu_links_to_parallex_cms_pages.rb"
          migration_template "add_name_beside_logo.rb.tt", "db/migrate/add_name_beside_logo_to_parallex_cms_pages.rb"
        end

        # The media library keeps files with Active Storage.
        def ensure_active_storage
          rails_command "active_storage:install" if Dir.glob("db/migrate/*active_storage*").empty?
        end

        # Rails ships a robots.txt that is all comments. The pages engine answers /robots.txt itself (it points
        # search engines at the sitemap), but a real file in public/ would win, so the empty one goes.
        def remove_default_robots
          path = File.join(destination_root, "public/robots.txt")
          return unless File.exist?(path)
          return unless File.readlines(path).all? { |line| line.strip.empty? || line.strip.start_with?("#") }

          remove_file "public/robots.txt"
        end

        def mount_engine_route
          # Not `route`: that puts new lines at the top of the file, and this must stay at the bottom so every
          # other mount (added before or after) is tried first.
          inject_into_file "config/routes.rb", "  mount ParallexCms::Pages::Engine => \"/\"\n", before: /^end\s*\z/
        end

        def add_menu_to_layout
          layout = "app/views/layouts/application.html.erb"
          return unless File.exist?(File.join(destination_root, layout))

          inject_into_file layout, "    <%= parallex_site_header %>\n    <%= parallex_business_header %>\n    <%= parallex_pages_menu %>\n", before: /^\s*<%= yield %>/
          inject_into_file layout, "    <%= parallex_site_head %>\n", before: /^\s*<%= stylesheet_link_tag/
          inject_into_file layout, "    <%= parallex_business_footer %>\n", after: /^\s*<%= yield %>\n/
        end

        # Seeds run once, when the database is first set up (db:setup, db:prepare on a new database), so a
        # later deploy never switches the announcement back on after the owner turned it off.
        def seed_coming_soon
          return unless options[:coming_soon]

          append_to_file "db/seeds.rb", <<~RUBY

            # The site launches hidden behind the coming-soon announcement. Turn it off at /manage/settings.
            ParallexCms::Pages::Setting.current.update!(coming_soon: true)
          RUBY
        end

        def print_post_install
          say "\nparallex_cms-pages installed.", :green
          say "  The site starts in coming-soon mode. Run bin/rails db:seed once, then open /manage/settings for the private preview link." if options[:coming_soon]
          say "  1. Run migrations: bin/rails db:migrate"
          say "  2. Needs parallex_cms-auth for the editing screens (without it they stay closed)."
          say "  3. Write pages at /manage/pages. Turn the coming-soon announcement on or off at /manage/settings.\n\n"
        end
      end
    end
  end
end
