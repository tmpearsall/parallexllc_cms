# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # What the owner has to order from each supplier, and where each line stands. She sets the status
      # by hand as she calls or writes to the supplier: nothing here talks to a supplier. Behind the
      # auth engine's login.
      class SupplierOrdersController < ApplicationController
        self.area = :support

        FILTERS = %w[open all].freeze

        before_action :require_columns

        def index
          @filter = FILTERS.include?(params[:show]) ? params[:show] : "open"
          lines = OrderItem.includes(:order).joins(:order)
                           .where(parallex_cms_commerce_orders: { status: Order.statuses.values_at("held", "paid", "in_production") })
                           .where.not(supplier: [nil, ""])
          lines = lines.where.not(supplier_status: "shipped") if @filter == "open"
          @by_supplier = lines.order(:created_at).group_by(&:supplier).sort.to_h
        end

        def update
          item = OrderItem.where.not(supplier: [nil, ""]).find(params[:id])
          status = params[:supplier_status].to_s
          if OrderItem::SUPPLIER_STATUSES.key?(status) && item.update(supplier_status: status)
            redirect_to admin_supplier_orders_path(show: params[:show]), notice: "Saved."
          else
            redirect_to admin_supplier_orders_path(show: params[:show]), alert: "Pick a status from the list."
          end
        end

        private

        def require_columns
          return if OrderItem.supplier_columns?

          render html: helpers.tag.main(class: "shop-admin") {
            helpers.safe_join([
              helpers.tag.h1("To order from suppliers"),
              helpers.tag.p("This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade " \
                            "and then bin/rails db:migrate.")
            ])
          }, layout: true
        end
      end
    end
  end
end
