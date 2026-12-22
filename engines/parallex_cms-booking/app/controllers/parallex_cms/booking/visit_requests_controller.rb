# frozen_string_literal: true

module ParallexCms
  module Booking
    # The public "Request a visit" page. Anyone can send one; nothing is charged or booked.
    class VisitRequestsController < ApplicationController
      # A person sends one or two at most. This is for scripts that fill the form over and over.
      rate_limit to: 5, within: 1.hour, only: :create,
                 with: -> { redirect_to visit_path, alert: "That is a lot of requests from one place. Please call us instead." }

      # A shop that has not run the upgrade has no table for these yet, so the page does not exist.
      before_action { head :not_found unless VisitRequest.table_exists? }

      def new
        @visit_request = VisitRequest.new
      end

      def create
        # A real person never sees the hidden "website" box, so anything in it is a script. Say thanks
        # and save nothing, so the script learns nothing.
        return redirect_to(visit_thanks_path) if params[:website].present?

        @visit_request = VisitRequest.new(visit_params)
        if @visit_request.save
          OwnerNotifier.notify(@visit_request)
          flash[:visit_phone] = @visit_request.phone
          redirect_to visit_thanks_path
        else
          render :new, status: :unprocessable_entity
        end
      end

      def thanks
        @phone = flash[:visit_phone]
      end

      private

      def visit_params
        params.require(:visit_request).permit(:name, :phone, :email, :best_times, :notes)
      end
    end
  end
end
