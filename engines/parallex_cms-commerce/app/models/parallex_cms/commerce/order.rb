# frozen_string_literal: true

module ParallexCms
  module Commerce
    class Order < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      has_many :order_items, dependent: :destroy
      has_many :refunds, dependent: :destroy

      # An order is made when the customer has paid, so it starts at "paid". The shop owner moves it
      # to "in production" while it is being made, then "fulfilled" (shown as Shipped) or "cancelled".
      # The numbers are stored, so new steps get new numbers and old ones never change.
      enum :status, { pending: 0, paid: 1, fulfilled: 2, cancelled: 3, in_production: 4, held: 5, refunded: 6 }, default: :pending

      STATUS_LABELS = {
        "pending" => "Waiting for payment", "held" => "Payment on hold", "paid" => "New", "in_production" => "In production",
        "fulfilled" => "Shipped", "cancelled" => "Cancelled", "refunded" => "Refunded"
      }.freeze

      # A shopper's orders: the ones placed with her email address, whatever the capitals.
      scope :for_email, ->(email) { where("lower(customer_email) = ?", email.to_s.strip.downcase) }

      # Orders that still need the owner to do something.
      scope :needs_work, -> { where(status: %i[held paid in_production]) }

      # A phone order may have no email (not everyone has one). Every other order must.
      validates :customer_email, presence: true, unless: :phone_order?
      validates :stripe_checkout_session_id, presence: true, uniqueness: true
      # These columns come from the upgrade; a shop that has not run it has neither the column nor the check.
      validates :tracking_number, length: { maximum: 100 }, if: -> { has_attribute?(:tracking_number) }
      validates :tracking_carrier, length: { maximum: 50 }, if: -> { has_attribute?(:tracking_carrier) }

      def self.tracking_columns?
        column_names.include?("tracking_number")
      end

      # Stripe keeps a card hold for about seven days; the warning starts on day five.
      HOLD_DAYS = 7
      HOLD_WARNING_DAYS = 5

      def self.hold_released_by_stripe(payment_intent_id)
        find_by(stripe_payment_intent_id: payment_intent_id, status: :held)&.update(status: :cancelled)
      end

      def phone_order?
        has_attribute?(:source) && source == "phone"
      end

      def self.phone_columns?
        column_names.include?("source")
      end

      # What a receipt says about how it was paid.
      def payment_label
        (has_attribute?(:payment_method) && payment_method.presence) || "Card (Stripe)"
      end

      def paid_on
        (has_attribute?(:paid_at) && paid_at) || created_at
      end

      # A receipt exists once the money has been taken.
      def receipt_available?
        paid? || in_production? || fulfilled?
      end

      # Lines on a receipt: a line the supplier could not supply was not charged, so it is left off.
      def receipt_items
        order_items.reject(&:supplier_out?)
      end

      def amount_paid_cents
        captured_cents || total_cents
      end

      # Money that can still be given back.
      def refundable_cents
        return 0 unless has_attribute?(:refunded_cents)

        [amount_paid_cents - refunded_cents, 0].max
      end

      def refundable?
        (paid? || in_production? || fulfilled?) && refundable_cents.positive?
      end

      def status_label
        STATUS_LABELS.fetch(status, status.to_s.humanize)
      end

      def start_production
        return refuse("Only a new order can be put into production.") unless paid?

        update(status: :in_production)
      end

      # Marks the order shipped. Tracking is optional: some orders go out with none.
      def ship(tracking_number: nil, tracking_carrier: nil)
        return refuse("This order is already shipped.") if fulfilled?
        return refuse("A cancelled order cannot be shipped.") if cancelled?
        return refuse("This order is not paid yet.") if pending?
        return refuse("The payment is still on hold. Confirm and charge first.") if held?

        changes = { status: :fulfilled }
        changes[:shipped_at] = Time.current if has_attribute?(:shipped_at)
        changes[:tracking_number] = tracking_number.to_s.strip.presence if has_attribute?(:tracking_number)
        changes[:tracking_carrier] = tracking_carrier.to_s.strip.presence if has_attribute?(:tracking_carrier)
        update(changes)
      end

      # The link buyers use to download what they bought. Good for 30 days; the owner can email a fresh one.
      def download_token
        signed_id(purpose: :download, expires_in: 30.days)
      end

      def digital_products
        order_items.filter_map { |item| Product.find_by(id: item.try(:product_id)) }.select { |product| product.digital? && product.download.attached? }.uniq
      end

      # A link the customer can follow, when the carrier is one we know.
      def tracking_url
        return nil unless has_attribute?(:tracking_number) && tracking_number.present?

        number = ERB::Util.url_encode(tracking_number.delete(" "))
        case tracking_carrier.to_s.downcase
        when /usps|u\.s\. postal/ then "https://tools.usps.com/go/TrackConfirmAction?tLabels=#{number}"
        when /ups/ then "https://www.ups.com/track?tracknum=#{number}"
        when /fedex/ then "https://www.fedex.com/fedextrack/?trknbr=#{number}"
        end
      end

      # Only changes the order's step. It does not refund the customer or put stock back: refunds are
      # made in Stripe, and stock is set by hand on the product.
      def cancel
        return release_hold if held?
        return refuse("This order is already cancelled.") if cancelled?
        return refuse("A shipped order cannot be cancelled here. Refund it in Stripe.") if fulfilled?

        update(status: :cancelled)
      end

      # When the held card payment stops being good.
      def hold_expires_at
        created_at + HOLD_DAYS.days
      end

      def hold_ending_soon?
        held? && Time.current >= created_at + HOLD_WARNING_DAYS.days
      end

      # What will be charged: the total, less any line the supplier cannot supply.
      def amount_to_charge_cents
        total_cents - order_items.select(&:supplier_out?).sum(&:line_total_cents)
      end

      # The owner has confirmed the goods can be had: take the money that was held. A line marked
      # "supplier is out" is left off, so the customer is charged only for what will ship.
      def confirm_and_charge
        return refuse("Only an order with its payment on hold can be charged.") unless held?
        return refuse("Nothing is left to charge. Cancel the hold instead.") unless amount_to_charge_cents.positive?

        amount = amount_to_charge_cents
        Stripe::PaymentIntent.capture(stripe_payment_intent_id, { amount_to_capture: amount })
        update({ status: :paid, captured_cents: amount }.merge(has_attribute?(:paid_at) ? { paid_at: Time.current } : {}))
      rescue Stripe::StripeError => e
        refuse("Stripe could not charge this payment: #{e.message} The order is still on hold.")
      end

      # A shop that has not yet run `parallex_cms:commerce:upgrade` has no address columns.
      def shipping_address?
        has_attribute?(:shipping_line1) && shipping_line1.present?
      end

      # The address as lines for a label or an email: name, street, "City, ST 12345", country.
      def ship_to_lines
        return [] unless shipping_address?

        [
          shipping_name,
          shipping_line1,
          shipping_line2,
          [shipping_city, [shipping_state, shipping_postal_code].compact_blank.join(" ")].compact_blank.join(", "),
          shipping_country
        ].compact_blank
      end

      # "Reston, VA" for a list. Blank when there is no address.
      def ship_to_summary
        return "" unless has_attribute?(:shipping_city)

        [shipping_city, shipping_state].compact_blank.join(", ")
      end

      def units
        order_items.sum(&:quantity)
      end

      private

      # Gives the customer's held money back: the card is never charged.
      def release_hold
        Stripe::PaymentIntent.cancel(stripe_payment_intent_id) if stripe_payment_intent_id.present?
        update(status: :cancelled)
      rescue Stripe::StripeError => e
        refuse("Stripe could not release the hold: #{e.message} The order is still on hold.")
      end

      def refuse(message)
        errors.add(:base, message)
        false
      end
    end
  end
end
