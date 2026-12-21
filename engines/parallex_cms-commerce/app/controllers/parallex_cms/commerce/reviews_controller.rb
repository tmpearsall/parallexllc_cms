# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A shopper's review of a product. Saved as pending: it shows only after the owner approves it.
    class ReviewsController < ApplicationController
      rate_limit to: 5, within: 1.hour, only: :create, with: -> { redirect_to products_path, alert: "Please try again later." }

      def create
        product = Product.active.find(params[:product_id])
        # A hidden box people never see. Only automated form-fillers write in it.
        return redirect_to(product_path(product), notice: "Thank you. Your review will appear once we have read it.") if params[:website].present?

        review = product.reviews.new(params.require(:review).permit(:name, :email, :rating, :body))
        if review.save
          redirect_to product_path(product), notice: "Thank you. Your review will appear once we have read it."
        else
          redirect_to product_path(product), alert: review.errors.full_messages.to_sentence
        end
      end
    end
  end
end
