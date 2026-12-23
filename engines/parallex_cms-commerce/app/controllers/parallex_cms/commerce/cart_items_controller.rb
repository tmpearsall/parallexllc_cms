# frozen_string_literal: true

module ParallexCms
  module Commerce
    class CartItemsController < ApplicationController
      SPECIAL_ORDER_NOTICE = "That choice is a special order, so we price it with you. " \
                             "Send us this and we will call or text you with a quote and a lead time."

      def create
        item = current_cart!.cart_items.new(cart_item_params)
        item.valid?
        # A special-order pick is not for the cart: the shop has to order it in, so it becomes a quote.
        return redirect_to(quote_path(quote_request: quote_prefill(item)), notice: SPECIAL_ORDER_NOTICE) if
          QuoteRequest.table_exists? && item.special_order_picks.any?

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

      # What goes into the quote form ahead of time, so the buyer does not retype their picks.
      def quote_prefill(item)
        product = item.variant.product
        colors = item.personalization_answers.except(CartItem.material_key).map { |name, value| "#{name}: #{value}" }.join(", ")
        { item: product.name, product_id: product.id, material: item.material, colors: colors.presence,
          quantity: item.quantity }.compact
      end

      def cart_item_params
        permitted = params.require(:cart_item).permit(:variant_id, :quantity, :personalization_text, personalization_choices: {})
        # A plain hash, so it is saved as the picks themselves and not as a wrapped params object.
        permitted[:personalization_choices] = permitted[:personalization_choices].to_h if permitted.key?(:personalization_choices)
        permitted
      end
    end
  end
end
