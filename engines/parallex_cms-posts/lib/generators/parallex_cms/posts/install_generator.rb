# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Posts
    module Generators
      # `bin/rails generate parallex_cms:posts:install` -- run automatically by
      # ParallexCms::AppGenerator for --with posts, and runnable by hand against any app.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "create_posts.rb.tt", "db/migrate/create_parallex_cms_posts_posts.rb"
        end

        def mount_engine_route
          route 'mount ParallexCms::Posts::Engine => "/blog"'
        end

        def ensure_active_storage
          say "Checking Active Storage is installed (this engine stores cover images via has_one_attached)...", :yellow
          rails_command "active_storage:install" if Dir.glob("db/migrate/*active_storage*").empty?
        end

        def print_post_install
          say "\nparallex_cms-posts installed.", :green
          say "  1. Run migrations: bin/rails db:migrate"
          say "  2. Needs parallex_cms-auth for the editing screens (without it they stay closed)."
          say "  3. Public blog at /blog, editing at /blog/admin/posts, feed at /blog/feed\n\n"
        end
      end
    end
  end
end
