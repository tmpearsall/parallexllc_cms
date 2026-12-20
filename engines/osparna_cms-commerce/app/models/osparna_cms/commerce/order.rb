# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Order < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      has_many :order_items, dependent: :destroy

      # An order is made when the customer has paid, so it starts at "paid". The shop owner moves it
      # to "in production" while it is being made, then "fulfilled" (shown as Shipped) or "cancelled".
      # The numbers are stored, so new steps get new numbers and old ones never change.
      enum :status, { pending: 0, paid: 1, fulfilled: 2, cancelled: 3, in_production: 4 }, default: :pending

      STATUS_LABELS = {
        "pending" => "Waiting for payment", "paid" => "New", "in_production" => "In production",
        "fulfilled" => "Shipped", "cancelled" => "Cancelled"
      }.freeze

      # A shopper's orders: the ones placed with her email address, whatever the capitals.
      scope :for_email, ->(email) { where("lower(customer_email) = ?", email.to_s.strip.downcase) }

      # Orders that still need the owner to do something.
      scope :needs_work, -> { where(status: %i[paid in_production]) }

      validates :customer_email, presence: true
      validates :stripe_checkout_session_id, presence: true, uniqueness: true
      # These columns come from the upgrade; a shop that has not run it has neither the column nor the check.
      validates :tracking_number, length: { maximum: 100 }, if: -> { has_attribute?(:tracking_number) }
      validates :tracking_carrier, length: { maximum: 50 }, if: -> { has_attribute?(:tracking_carrier) }

      def self.tracking_columns?
        column_names.include?("tracking_number")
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

        changes = { status: :fulfilled }
        changes[:shipped_at] = Time.current if has_attribute?(:shipped_at)
        changes[:tracking_number] = tracking_number.to_s.strip.presence if has_attribute?(:tracking_number)
        changes[:tracking_carrier] = tracking_carrier.to_s.strip.presence if has_attribute?(:tracking_carrier)
        update(changes)
      end

      # Only changes the order's step. It does not refund the customer or put stock back: refunds are
      # made in Stripe, and stock is set by hand on the product.
      def cancel
        return refuse("This order is already cancelled.") if cancelled?
        return refuse("A shipped order cannot be cancelled here. Refund it in Stripe.") if fulfilled?

        update(status: :cancelled)
      end

      # A shop that has not yet run `osparna_cms:commerce:upgrade` has no address columns.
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

      def refuse(message)
        errors.add(:base, message)
        false
      end
    end
  end
end
