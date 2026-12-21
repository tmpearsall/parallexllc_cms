# frozen_string_literal: true

module ParallexCms
  module Auth
    # The owner's list of people who can sign in, and what each may open.
    class UsersController < ApplicationController
      before_action :require_authentication
      restrict_to :team
      before_action :set_user, only: %i[edit update destroy invite]

      def index
        @users = User.order(:email_address)
      end

      def new
        @user = User.new(role: "editor")
      end

      def create
        @user = User.new(user_params.merge(password: SecureRandom.hex(24)))
        if @user.save
          redirect_to users_path, notice: invitation_notice(@user)
        else
          render :new, status: :unprocessable_entity
        end
      end

      def edit
      end

      def update
        if losing_last_owner?(@user, user_params[:role])
          @user.errors.add(:role, "can't change: there must always be at least one owner")
          return render :edit, status: :unprocessable_entity
        end
        if @user.update(user_params.slice(:role))
          redirect_to users_path, notice: "Saved."
        else
          render :edit, status: :unprocessable_entity
        end
      end

      def destroy
        if @user == current_user
          redirect_to users_path, alert: "You can't remove your own account."
        elsif losing_last_owner?(@user, nil)
          redirect_to users_path, alert: "There must always be at least one owner."
        else
          @user.destroy
          redirect_to users_path, notice: "#{@user.email_address} was removed and can no longer sign in."
        end
      end

      def invite
        redirect_to users_path, notice: invitation_notice(@user)
      end

      private
        def set_user
          @user = User.find(params[:id])
        end

        def user_params
          params.require(:user).permit(:email_address, :role)
        end

        def losing_last_owner?(user, new_role)
          user.owner? && new_role != "owner" && User.owners_count <= 1
        end

        def invitation_notice(user)
          InvitationsMailer.invite(user, invited_by: current_user).deliver_now
          "An email went to #{user.email_address} so they can choose a password."
        rescue StandardError => e
          Rails.logger.error("invitation email failed: #{e.class} #{e.message.to_s[0, 200]}")
          "The account for #{user.email_address} is ready, but the email could not be sent. They can use \"Forgot password?\" on the sign-in page."
        end
    end
  end
end
