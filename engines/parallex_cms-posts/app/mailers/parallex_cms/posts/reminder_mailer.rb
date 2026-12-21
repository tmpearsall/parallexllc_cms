# frozen_string_literal: true

module ParallexCms
  module Posts
    class ReminderMailer < ActionMailer::Base
      layout false

      default from: -> {
        ActionMailer::Base.default_params[:from].presence ||
          ENV["MAIL_FROM"].to_s.strip.presence ||
          "no-reply@#{ActionMailer::Base.default_url_options[:host] || "localhost"}"
      }

      def nudge(user, days:)
        @days = days
        @ideas = Idea.waiting.limit(3).pluck(:title)
        @drafts = Post.where(status: "draft").order(updated_at: :desc).limit(3).pluck(:title)
        @site = ActionMailer::Base.default_url_options[:host]
        @write_url = new_admin_post_url
        @ideas_url = admin_ideas_url
        @settings_url = admin_settings_url
        mail to: user.email_address, subject: "A little nudge to write something"
      end
    end
  end
end
