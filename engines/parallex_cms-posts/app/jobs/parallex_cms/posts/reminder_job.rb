# frozen_string_literal: true

module ParallexCms
  module Posts
    # Runs once a day from Solid Queue's schedule (config/recurring.yml).
    class ReminderJob < ActiveJob::Base
      queue_as :default

      def perform
        Reminder.run!
      end
    end
  end
end
