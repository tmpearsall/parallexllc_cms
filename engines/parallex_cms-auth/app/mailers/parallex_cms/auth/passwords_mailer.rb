# frozen_string_literal: true

module ParallexCms
  module Auth
    class PasswordsMailer < ApplicationMailer
      def reset(user)
        @user = user
        @edit_password_url = edit_password_url(user.generate_token_for(:password_reset))
        mail subject: "Reset your admin password", to: user.email_address
      end
    end
  end
end
