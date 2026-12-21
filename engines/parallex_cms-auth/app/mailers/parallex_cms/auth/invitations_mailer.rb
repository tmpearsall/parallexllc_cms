# frozen_string_literal: true

module ParallexCms
  module Auth
    class InvitationsMailer < ApplicationMailer
      def invite(user, invited_by: nil)
        @user = user
        @invited_by = invited_by
        @set_password_url = edit_password_url(user.generate_token_for(:invitation))
        mail subject: "You have been invited to help run the site", to: user.email_address
      end
    end
  end
end
