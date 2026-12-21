# frozen_string_literal: true

module ParallexCms
  module Posts
    # Works out whether the blog has gone quiet, and tells the people who write it. Safe to run every
    # day: it speaks only once per reminder period.
    module Reminder
      def self.last_activity_at
        Post.published.maximum(:published_at) || Setting.current.created_at
      end

      def self.days_quiet(now = Time.current)
        ((now - last_activity_at) / 1.day).floor
      end

      def self.quiet?(now = Time.current)
        setting = Setting.current
        setting.reminders_on? && days_quiet(now) >= setting.reminder_days
      end

      def self.due?(now = Time.current)
        setting = Setting.current
        quiet?(now) && (setting.reminder_last_sent_at.nil? || now - setting.reminder_last_sent_at >= setting.reminder_days.days)
      end

      # Accounts that can write posts. Needs the auth engine; without it nobody can be emailed.
      def self.recipients
        return [] unless defined?(ParallexCms::Auth::User)

        ParallexCms::Auth::User.order(:id).select { |user| user.can?(:posts) }
      end

      # :off, :not_due, :nobody, :failed or :sent
      def self.run!(now: Time.current)
        return :off unless Setting.current.reminders_on?
        return :not_due unless due?(now)

        people = recipients
        return :nobody if people.empty?

        sent = people.count do |user|
          ReminderMailer.nudge(user, days: days_quiet(now)).deliver_now
          true
        rescue StandardError => e
          Rails.logger&.error("[parallex_cms posts] reminder email failed: #{e.class}")
          false
        end
        return :failed if sent.zero?

        Setting.current.update!(reminder_last_sent_at: now)
        :sent
      end

      # The line shown at the top of the editing screens when the blog has gone quiet, or nil.
      def self.banner
        return nil unless quiet?

        days = days_quiet
        "It has been #{days} #{'day'.pluralize(days)} since the last post. A short one is fine."
      end
    end
  end
end
