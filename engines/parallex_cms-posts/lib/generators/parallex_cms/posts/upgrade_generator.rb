# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Posts
    module Generators
      # `bin/rails generate parallex_cms:posts:upgrade` -- for a site installed with an older version of
      # this engine. Copies the migrations for what was added since, and the daily reminder job; then
      # run `bin/rails db:migrate`.
      class UpgradeGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          migration_template "add_ideas_and_reminders.rb.tt", "db/migrate/add_ideas_and_reminders_to_parallex_cms_posts.rb"
        end

        def schedule_reminders
          ParallexCms::Posts::Generators.add_reminder_schedule(self)
        end

        def print_post_upgrade
          say "\nNow run: bin/rails db:migrate", :green
        end
      end

      RECURRING_ENTRY = <<~YAML.freeze
        # Added by parallex_cms-posts: a gentle email when the blog has gone quiet.
        post_reminder:
          class: ParallexCms::Posts::ReminderJob
          schedule: every day at 9am
      YAML

      # Adds the daily reminder to Solid Queue's schedule (production only), once.
      def self.add_reminder_schedule(generator)
        path = "config/recurring.yml"
        return unless File.exist?(File.join(generator.destination_root, path))
        return if File.read(File.join(generator.destination_root, path)).include?("ParallexCms::Posts::ReminderJob")

        entry = RECURRING_ENTRY.lines.map { |line| "  #{line}" }.join
        generator.append_to_file path, "\n#{entry}"
      end
    end
  end
end
