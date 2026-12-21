# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Unpaid carts that have an email on them, so the owner can write to the shopper herself.
      # Nothing is sent from here. Sits behind the auth engine's login.
      class AbandonedCartsController < ApplicationController
        self.area = :support

        before_action :require_columns

        def index
          @carts = Cart.abandoned.includes(cart_items: { variant: :product }).order(last_activity_at: :desc).limit(200)
        end

        # Flips the "contacted" mark for one cart.
        def update
          cart = Cart.abandoned.find(params[:id])
          cart.update!(contacted_at: cart.contacted? ? nil : Time.current)
          redirect_to admin_abandoned_carts_path
        end

        private

        def require_columns
          return if Cart.contact_columns?

          render html: helpers.tag.main(class: "shop-admin") {
            helpers.safe_join([
              helpers.tag.h1("Abandoned carts"),
              helpers.tag.p("This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade " \
                            "and then bin/rails db:migrate.")
            ])
          }, layout: true
        end
      end
    end
  end
end
