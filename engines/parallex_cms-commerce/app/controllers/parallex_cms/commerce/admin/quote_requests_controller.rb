# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The shop owner's list of quote requests and the page for one. Sits behind the auth engine's login.
      class QuoteRequestsController < ApplicationController
        self.area = :support

        FILTERS = %w[open won lost all].freeze

        before_action :require_table
        before_action :set_quote_request, only: %i[show update]

        def index
          @filter = FILTERS.include?(params[:show]) ? params[:show] : "open"
          @counts = {
            "open" => QuoteRequest.open_requests.count, "won" => QuoteRequest.won.count,
            "lost" => QuoteRequest.lost.count, "all" => QuoteRequest.count
          }
          @quote_requests = requests_for(@filter).order(created_at: :desc).limit(200)
        end

        def show; end

        def update
          attributes = { status: params.dig(:quote_request, :status), owner_note: params.dig(:quote_request, :owner_note) }

          dollars = params.dig(:quote_request, :quoted_dollars).to_s.strip
          if dollars.present?
            cents = ParallexCms::Commerce.dollars_to_cents(dollars)
            if cents.nil?
              @quote_request.errors.add(:base, "The quoted price must be an amount like 450 or 450.00.")
              return render(:show, status: :unprocessable_entity)
            end
            attributes[:quoted_total_cents] = cents
          else
            attributes[:quoted_total_cents] = nil
          end

          unless QuoteRequest.statuses.key?(attributes[:status])
            @quote_request.errors.add(:base, "Pick a status from the list.")
            return render(:show, status: :unprocessable_entity)
          end

          if @quote_request.update(attributes)
            redirect_to admin_quote_request_path(@quote_request), notice: "Saved."
          else
            render :show, status: :unprocessable_entity
          end
        end

        private

        # A shop installed before quote requests existed has no table for them until it upgrades.
        def require_table
          return if QuoteRequest.table_exists?

          render html: helpers.tag.main(class: "shop-admin") {
            helpers.safe_join([
              helpers.tag.h1("Quote requests"),
              helpers.tag.p("This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade " \
                            "and then bin/rails db:migrate.")
            ])
          }, layout: true
        end

        def set_quote_request
          @quote_request = QuoteRequest.find(params[:id])
        end

        def requests_for(filter)
          case filter
          when "open" then QuoteRequest.open_requests
          when "won" then QuoteRequest.won
          when "lost" then QuoteRequest.lost
          else QuoteRequest.all
          end
        end
      end
    end
  end
end
