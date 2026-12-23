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
            "add_seo_media_and_redirects" => "add_seo_media_and_redirects_to_parallex_cms_pages",
            "add_business_details" => "add_business_details_to_parallex_cms_pages",
            "add_identity" => "add_identity_to_parallex_cms_pages",
            "add_menu_links" => "add_menu_links_to_parallex_cms_pages",
            "add_name_beside_logo" => "add_name_beside_logo_to_parallex_cms_pages"
          }.each do |template, file|
            migration_template "#{template}.rb.tt", "db/migrate/#{file}.rb"
          end
        end

        # The media library keeps files with Active Storage.
        def ensure_active_storage
          rails_command "active_storage:install" if Dir.glob("db/migrate/*active_storage*").empty?
        end

        # Puts the phone number at the top and the address and hours at the bottom of the layout, unless
        # they are already there.
        def add_business_details_to_layout
          layout = "app/views/layouts/application.html.erb"
          path = File.join(destination_root, layout)
          return unless File.exist?(path)

          text = File.read(path)
          unless text.include?("parallex_business_header")
            inject_into_file layout, "    <%= parallex_business_header %>\n", before: /^\s*<%= parallex_pages_menu %>/
          end
          unless text.include?("parallex_business_footer")
            inject_into_file layout, "    <%= parallex_business_footer %>\n", after: /^\s*<%= yield %>\n/
          end
        end

        # The logo and tagline at the top, and the favicon in the head, unless they are already there.
        def add_identity_to_layout
          layout = "app/views/layouts/application.html.erb"
          path = File.join(destination_root, layout)
          return unless File.exist?(path)

          text = File.read(path)
          unless text.include?("parallex_site_header")
            inject_into_file layout, "    <%= parallex_site_header %>\n", before: /^\s*<%= parallex_business_header %>/
          end
          unless text.include?("parallex_site_head")
            inject_into_file layout, "    <%= parallex_site_head %>\n", before: /^\s*<%= stylesheet_link_tag/
          end
        end

        def print_post_upgrade
          say "\nNow run: bin/rails db:migrate", :green
          say "Logo, favicon and tagline are at /manage/identity."
          say "Business details are at /manage/business. An older layout keeps plain organization data for search engines;"
          say "a site built after this change sends the local business (address, hours) instead."
        end
      end
    end
  end
end
