# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The owner takes an order over the phone: items, who it is for and where it goes, then either
      # records that it was already paid (cash, check, her own card reader) or gets a Stripe payment
      # link to give the customer. Card numbers never come into this shop. Behind the auth engine's login.
      class PhoneOrdersController < ApplicationController
        self.area = :support

        SLOTS = 6
        DETAIL_FIELDS = %i[customer_name customer_email customer_phone shipping_name shipping_line1 shipping_line2
                           shipping_city shipping_state shipping_postal_code shipping_country].freeze

        before_action :require_columns

        def new
          @variants = variants
        end

        def create
          @variants = variants
          @details = params.fetch(:order, {}).permit(*DETAIL_FIELDS).to_h.symbolize_keys
          lines = chosen_lines
          @problems = []
          @problems << "Add at least one item." if lines.empty?
          @problems << "Choose how it is paid." unless %w[paid link].include?(params[:payment])

          cart = Cart.new(source: "phone", email: @details[:customer_email].to_s.strip.presence, customer_phone: @details[:customer_phone].to_s.strip.presence,
                          last_activity_at: Time.current)
          lines.each do |variant, quantity|
            item = cart.cart_items.build(variant: variant, quantity: quantity)
            @problems.concat(item.errors.full_messages.map { |m| "#{variant.product.name}: #{m}" }) unless item.valid?
          end
          return render(:new, status: :unprocessable_entity) if @problems.any?

          cart.save!
          params[:payment] == "paid" ? record_paid(cart) : make_link(cart)
        end

        private

        def record_paid(cart)
          order = ManualOrder.new(cart, @details, params[:payment_method]).call
          redirect_to admin_order_path(order), notice: "Order saved as paid (#{order.payment_label}). You can print its receipt below."
        end

        def make_link(cart)
          session = StripeCheckoutSession.new(cart, success_url: checkout_success_url(session_id: "{CHECKOUT_SESSION_ID}"),
                                                    cancel_url: root_url).create
          @link = session.url
          render :link
        rescue Stripe::StripeError => e
          cart.destroy
          @problems = ["Stripe could not make the link: #{e.message}"]
          render :new, status: :unprocessable_entity
        end

        # [[variant, quantity], ...] for each filled slot.
        def chosen_lines
          slots = params.fetch(:lines, {}).values.first(SLOTS)
          slots.filter_map do |slot|
            next if slot[:variant_id].blank?

            variant = Variant.includes(:product).find_by(id: slot[:variant_id])
            quantity = slot[:quantity].to_i
            [variant, quantity.positive? ? quantity : 1] if variant
          end
        end

        def variants
          Variant.includes(:product).joins(:product).where(parallex_cms_commerce_products: { active: true })
                 .order("parallex_cms_commerce_products.name", :id)
        end

        def require_columns
          return if Order.phone_columns?

          render html: helpers.tag.main(class: "shop-admin") {
            helpers.safe_join([
              helpers.tag.h1("Take a phone order"),
              helpers.tag.p("This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade " \
                            "and then bin/rails db:migrate.")
            ])
          }, layout: true
        end
      end
    end
  end
end
