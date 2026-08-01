# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module OsparnaCms
  module TryOn
    module Generators
      # `bin/rails generate osparna_cms:try_on:install` -- run automatically by
      # OsparnaCms::AppGenerator when a new app is generated with --with try-on, but
      # also runnable directly against any existing Rails app.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migration
          migration_template "migration.rb.tt", "db/migrate/create_osparna_cms_try_on_items.rb"
        end

        def mount_engine_route
          route 'mount OsparnaCms::TryOn::Engine => "/try-on"'
        end

        def ensure_active_storage
          say "Checking Active Storage is installed (this engine stores item photos via has_one_attached)...", :yellow
          rails_command "active_storage:install" unless File.exist?("db/migrate").then { |dir| Dir.glob("#{dir}/*active_storage*").any? }
        end

        def print_post_install
          say "\nosparna_cms-try_on installed.", :green
          say "  1. Run migrations:      bin/rails db:migrate"
          say "  2. Set GEMINI_API_KEY in your .env (get one from https://aistudio.google.com/apikey)"
          say "  3. Add items via the Rails console or a seed:"
          say "       OsparnaCms::TryOn::Item.create!(name: \"...\").photo.attach(io: File.open(\"...\"), filename: \"...\")"
          say "  4. Visit /try-on\n\n"
        end
      end
    end
  end
end
