# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class ReviewsController < ApplicationController
        self.area = :support

        FILTERS = %w[pending approved rejected].freeze

        def index
          @filter = FILTERS.include?(params[:show]) ? params[:show] : "pending"
          @counts = FILTERS.index_with { |status| Review.where(status: status).count }
          @reviews = Review.where(status: @filter).includes(:product).recent_first.limit(200)
        end

        def update
          review = Review.find(params[:id])
          status = params[:status]
          if Review::STATUSES.include?(status) && review.update(status: status)
            redirect_to admin_reviews_path(show: params[:show]), notice: "Review #{status}."
          else
            redirect_to admin_reviews_path, alert: "That did not work."
          end
        end

        def destroy
          Review.find(params[:id]).destroy
          redirect_to admin_reviews_path(show: params[:show]), notice: "Review deleted."
        end
      end
    end
  end
end
