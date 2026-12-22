# frozen_string_literal: true

module ParallexCms
  module Booking
    module Admin
      # The owner's list of visit requests and the page for one. Sits behind the auth engine's login.
      class VisitRequestsController < ApplicationController
        FILTERS = %w[open done cancelled all].freeze

        before_action :require_table
        before_action :set_visit_request, only: %i[show update]

        def index
          @filter = FILTERS.include?(params[:show]) ? params[:show] : "open"
          @counts = { "open" => VisitRequest.open_requests.count, "done" => VisitRequest.done.count,
                      "cancelled" => VisitRequest.cancelled.count, "all" => VisitRequest.count }
          @visit_requests = requests_for(@filter).order(created_at: :desc).limit(200)
        end

        def show; end

        def update
          status = params.dig(:visit_request, :status)
          unless VisitRequest.statuses.key?(status)
            @visit_request.errors.add(:base, "Pick a status from the list.")
            return render(:show, status: :unprocessable_entity)
          end

          if @visit_request.update(status: status, owner_note: params.dig(:visit_request, :owner_note))
            redirect_to admin_visit_request_path(@visit_request), notice: "Saved."
          else
            render :show, status: :unprocessable_entity
          end
        end

        private

        def require_table
          return if VisitRequest.table_exists?

          render html: helpers.tag.main {
            helpers.safe_join([
              helpers.tag.h1("Visit requests"),
              helpers.tag.p("This site needs an upgrade first. Run bin/rails generate parallex_cms:booking:upgrade " \
                            "and then bin/rails db:migrate.")
            ])
          }, layout: true
        end

        def set_visit_request
          @visit_request = VisitRequest.find(params[:id])
        end

        def requests_for(filter)
          case filter
          when "open" then VisitRequest.open_requests
          when "done" then VisitRequest.done
          when "cancelled" then VisitRequest.cancelled
          else VisitRequest.all
          end
        end
      end
    end
  end
end
