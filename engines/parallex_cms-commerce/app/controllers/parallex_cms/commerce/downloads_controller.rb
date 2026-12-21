# frozen_string_literal: true

module ParallexCms
  module Commerce
    # What a buyer downloads after paying. The link carries a signed, expiring token for her order, so no
    # login is needed and no one else's order can be reached by guessing numbers.
    class DownloadsController < ApplicationController
      before_action :set_order

      def show
        @products = @order.digital_products
      end

      def file
        product = @order.digital_products.find { |candidate| candidate.id == params[:product_id].to_i }
        return head(:not_found) unless product

        redirect_to main_app.rails_blob_path(product.download, disposition: "attachment")
      end

      private

      def set_order
        @order = Order.find_signed(params[:token], purpose: :download)
        head :not_found unless @order&.receipt_available?
      end
    end
  end
end
