# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class RefundsController < ApplicationController
        self.area = :support

        def create
          order = Order.find(params[:order_id])
          unless params[:confirm_refund] == "1"
            return redirect_to(admin_order_path(order), alert: "Tick the box to confirm. A refund cannot be undone.")
          end

          cents = ParallexCms::Commerce.dollars_to_cents(params[:amount])
          refunder = Refunder.new(order, amount_cents: cents, reason: params[:reason], restock: params[:restock] == "1")
          if refunder.call
            redirect_to admin_order_path(order), notice: "Refunded #{format('$%.2f', cents / 100.0)} to the customer's card."
          else
            redirect_to admin_order_path(order), alert: refunder.error
          end
        end
      end
    end
  end
end
