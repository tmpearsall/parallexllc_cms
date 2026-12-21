# frozen_string_literal: true

module ParallexCms
  module Posts
    # The blog's own settings: how often to nudge, how the writing should sound, and a daily cap
    # on AI requests so a bug or a stuck button cannot run up a bill. One row.
    class Setting < ApplicationRecord
      self.table_name_prefix = "parallex_cms_posts_"

      DAILY_AI_LIMIT = 20

      validates :reminder_days, numericality: { only_integer: true, in: 0..365 }
      validates :voice_notes, length: { maximum: 3000 }

      def self.current
        first || create!
      end

      def reminders_on? = reminder_days.to_i.positive?

      # Counts one AI request against today's limit. Returns false when today's limit is used up.
      def use_ai_call!
        today = Date.current
        reset = ai_calls_on != today
        return false if !reset && ai_calls_today >= DAILY_AI_LIMIT

        update!(ai_calls_on: today, ai_calls_today: reset ? 1 : ai_calls_today + 1)
        true
      end
    end
  end
end
