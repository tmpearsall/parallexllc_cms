# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Commerce
    module Generators
      # `bin/rails generate parallex_cms:commerce:customer_accounts` -- gives shoppers an account (sign up,
      # confirm by email, sign in, reset a password) using the Devise gem, with an account page at
      # /shop/account. The Customer model lives in the shop's own app, as Devise expects, so the shop
      # can change it freely. Needs `gem "devise"` in the Gemfile; `parallex_cms new ... --customer-accounts`
      # adds it for you.
      class CustomerAccountsGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def require_devise
          return if defined?(::Devise)

          raise Thor::Error, 'Add gem "devise" to your Gemfile and run bundle install first.'
        end

        def install_devise
          return if File.exist?(File.join(destination_root, "config/initializers/devise.rb"))

          generate "devise:install"
        end

        def send_mail_from_the_shop_address
          path = File.join(destination_root, "config/initializers/devise.rb")
          return unless File.exist?(path)

          text = File.read(path)
          text = text.sub(/config\.mailer_sender = .*$/, 'config.mailer_sender = ENV.fetch("MAIL_FROM", "no-reply@example.com")')
          File.write(path, text)
        end

        def copy_customer_model
          template "customer.rb.tt", "app/models/customer.rb"
        end

        def copy_customers_migration
          migration_template "create_customers.rb.tt", "db/migrate/create_customers.rb"
        end

        def mount_devise_routes
          route "devise_for :customers"
        end

        def print_post_install
          say "\nCustomer accounts installed.", :green
          say "  1. Run migrations: bin/rails db:migrate"
          say "  2. Mail must work for sign-up confirmation (set SMTP_* or POSTMARK_SERVER_TOKEN and MAIL_FROM)."
          say "  3. Shoppers sign up at /customers/sign_up and see their orders at /shop/account\n\n"
        end
      end
    end
  end
end
