# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Auth
    module Generators
      # `bin/rails generate parallex_cms:auth:install` -- run automatically by
      # ParallexCms::AppGenerator when a new app is generated with --with auth, but also
      # runnable directly against any existing Rails app.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        class_option :admin_email, type: :string, default: nil,
          desc: "Seed the site operator's account with this email at install time"

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "create_users.rb.tt", "db/migrate/create_parallex_cms_auth_users.rb"
          migration_template "create_sessions.rb.tt", "db/migrate/create_parallex_cms_auth_sessions.rb"
          migration_template "add_role_to_users.rb.tt", "db/migrate/add_role_to_parallex_cms_auth_users.rb"
        end

        def mount_engine_route
          route 'mount ParallexCms::Auth::Engine => "/admin"'
        end

        def seed_admin_account
          return unless options[:admin_email].present?

          append_to_file "db/seeds.rb", template_content("admin_seed.rb.tt", admin_email: options[:admin_email])
        end

        def print_post_install
          say "\nparallex_cms-auth installed.", :green
          say "  1. Run migrations: bin/rails db:migrate"
          if options[:admin_email].present?
            say "  2. Seed the admin account: bin/rails db:seed"
            say "  3. Sign in at /admin, then use 'Forgot password?' to set a real password (needs a configured mailer)."
          else
            say "  2. Create the admin account via the Rails console:"
            say "       ParallexCms::Auth::User.create!(email_address: \"...\", password: SecureRandom.hex(20))"
            say "     Then use 'Forgot password?' at /admin to set a real password via emailed reset link."
          end
          say "  To gate a view behind this login elsewhere in the app: include ParallexCms::Auth::Authentication\n\n"
        end

        private

        def template_content(name, locals)
          ERB.new(File.read(find_in_source_paths(name)), trim_mode: "-").result_with_hash(locals)
        end
      end
    end
  end
end
