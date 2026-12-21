# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A shopper's account page: her orders, tracking and saved address. Sign-up, sign-in, password and
    # email changes and deleting the account are Devise's own screens. Only works in a shop that ran
    # `parallex_cms:commerce:customer_accounts`; otherwise the page is a 404.
    class AccountsController < ApplicationController
      ADDRESS_FIELDS = %i[shipping_name shipping_line1 shipping_line2 shipping_city shipping_state
                          shipping_postal_code shipping_country].freeze

      before_action { head :not_found unless customer_accounts? }
      before_action :authenticate_customer!

      def show
        @customer = current_customer
        @orders = Order.for_email(@customer.email).order(created_at: :desc).limit(100)
      end

      def update
        if current_customer.update(params.require(:customer).permit(*ADDRESS_FIELDS))
          redirect_to account_path, notice: "Address saved."
        else
          redirect_to account_path, alert: current_customer.errors.full_messages.join(", ")
        end
      end
    end
  end
end
