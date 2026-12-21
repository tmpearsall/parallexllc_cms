# frozen_string_literal: true

module ParallexCms
  module Auth
    class PasswordsController < ApplicationController
      before_action :set_user_by_token, only: %i[edit update]
      rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_password_path, alert: "Try again later." }

      def new
      end

      def create
        # Always the same response whether or not the email matches a real account --
        # otherwise this form becomes a way to check which emails have admin accounts.
        if user = User.find_by(email_address: params[:email_address])
          PasswordsMailer.reset(user).deliver_now
        end
        redirect_to new_session_path, notice: "If that email has an account, we've sent reset instructions."
      end

      def edit
      end

      def update
        if @user.update(params.permit(:password, :password_confirmation))
          @user.sessions.destroy_all
          redirect_to new_session_path, notice: "Password has been reset."
        else
          redirect_to edit_password_path(params[:token]), alert: "Passwords did not match."
        end
      end

      private

      def set_user_by_token
        @user = User.find_by_token_for(:password_reset, params[:token]) ||
          User.find_by_token_for(:invitation, params[:token])
        redirect_to new_password_path, alert: "That link is not valid or has expired. Ask for a new one here." unless @user
      end
    end
  end
end
