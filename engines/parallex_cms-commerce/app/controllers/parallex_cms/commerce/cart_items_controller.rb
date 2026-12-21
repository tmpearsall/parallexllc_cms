# frozen_string_literal: true

module ParallexCms
  module Commerce
    class CartItemsController < ApplicationController
      def create
        item = current_cart!.cart_items.new(cart_item_params)
        if item.save
          redirect_to cart_path, notice: "Added to cart."
        else
          redirect_to product_path(item.variant&.product_id || params.dig(:cart_item, :variant_id)),
            alert: item.errors.full_messages.join(", ")
        end
      end

      def update
        item = current_cart.cart_items.find(params[:id])
        if item.update(quantity: params.require(:cart_item)[:quantity])
          redirect_to cart_path
        else
          redirect_to cart_path, alert: item.errors.full_messages.join(", ")
        end
      end

      def destroy
        current_cart&.cart_items&.find(params[:id])&.destroy
        redirect_to cart_path
      end

      private

      def cart_item_params
        permitted = params.require(:cart_item).permit(:variant_id, :quantity, :personalization_text, personalization_choices: {})
        # A plain hash, so it is saved as the picks themselves and not as a wrapped params object.
        permitted[:personalization_choices] = permitted[:personalization_choices].to_h if permitted.key?(:personalization_choices)
        permitted
      end
    end
  end
end
