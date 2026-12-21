# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Api
      module V1
        class OrdersController < BaseController
          MAX_LIMIT = 100
          before_action :require_write, only: :tracking

          # GET /shop/api/v1/orders?status=ready|shipped|all&after_id=0&limit=50
          # "ready" is the orders waiting to ship: paid or in production, with an address.
          def index
            limit = params[:limit].to_i.clamp(1, MAX_LIMIT) if params[:limit].present?
            limit ||= 50
            scope = scope_for(params[:status].presence || "ready").where("#{Order.table_name}.id > ?", params[:after_id].to_i)
            batch = scope.includes(:order_items).order(:id).limit(limit).to_a
            orders = params[:status].presence.in?([nil, "ready"]) ? batch.select(&:shipping_address?) : batch
            render json: { orders: orders.map { |order| OrderJson.call(order) },
                           next_after_id: (batch.last.id if batch.size == limit) }
          end

          def show
            render json: { order: OrderJson.call(Order.includes(:order_items).find(params[:id])) }
          end

          # POST /shop/api/v1/orders/:id/tracking  { tracking_number, carrier, notify }
          # Marks the order shipped, records the tracking, and (notify=true) emails the customer.
          def tracking
            order = Order.find(params[:id])
            if order.ship(tracking_number: params[:tracking_number], tracking_carrier: params[:carrier])
              notified = params[:notify].to_s.in?(%w[1 true]) ? ShipmentNotice.deliver(order) : false
              render json: { order: OrderJson.call(order), customer_notified: notified }
            else
              render json: { error: order.errors.full_messages.to_sentence }, status: :unprocessable_entity
            end
          end

          private

          def scope_for(status)
            case status
            when "ready" then Order.where(status: %i[paid in_production])
            when "shipped" then Order.where(status: :fulfilled)
            when "all" then Order.all
            else Order.none
            end
          end
        end
      end
    end
  end
end
