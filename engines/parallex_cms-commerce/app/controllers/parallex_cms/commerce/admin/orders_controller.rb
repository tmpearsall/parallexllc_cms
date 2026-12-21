# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The shop owner's list of orders and the page for one order. The rules for moving an order
      # between steps live in the Order model; this only reads the request and shows the result.
      class OrdersController < ApplicationController
        self.area = :support

        FILTERS = %w[to_do shipped cancelled all].freeze

        before_action :set_order, only: %i[show update]

        def index
          @filter = FILTERS.include?(params[:show]) ? params[:show] : "to_do"
          @counts = {
            "to_do" => Order.needs_work.count, "shipped" => Order.fulfilled.count,
            "cancelled" => Order.cancelled.count, "all" => Order.count
          }
          @orders = orders_for(@filter).includes(:order_items).order(created_at: :desc).limit(200)
        end

        def show; end

        def update
          notice =
            case params[:step]
            when "start_production" then "Marked as in production." if @order.start_production
            when "ship" then ship_order
            when "confirm_charge" then "Charged. The order is now new, ready to make or ship." if @order.confirm_and_charge
            when "cancel" then cancel_order
            else
              @order.errors.add(:base, "That is not something this page can do.")
              nil
            end

          if notice
            redirect_to admin_order_path(@order), notice: notice
          else
            render :show, status: :unprocessable_entity
          end
        end

        private

        def set_order
          @order = Order.includes(:order_items).find(params[:id])
        end

        def orders_for(filter)
          case filter
          when "to_do" then Order.needs_work
          when "shipped" then Order.fulfilled
          when "cancelled" then Order.cancelled
          else Order.all
          end
        end

        def tracking_params
          params.fetch(:order, {}).permit(:tracking_number, :tracking_carrier).to_h.symbolize_keys
        end

        def ship_order
          return nil unless @order.ship(**tracking_params)

          return "Marked as shipped." unless params[:notify] == "1"

          ShipmentNotice.deliver(@order) ? "Marked as shipped, and #{@order.customer_email} was emailed." : "Marked as shipped. The email could not be sent."
        end

        # Cancelling needs the box ticked, because it cannot be undone from this page.
        def cancel_order
          unless params[:confirm_cancel] == "1"
            @order.errors.add(:base, "Tick the box to confirm you want to cancel this order.")
            return nil
          end

          (@order.held? ? "Hold released. The customer was not charged." : "Order cancelled. The customer was not refunded; do that in Stripe.") if @order.cancel
        end
      end
    end
  end
end
