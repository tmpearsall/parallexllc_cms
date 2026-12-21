# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # A receipt for one paid order that the owner can print or email, for the customer's own records
      # (insurance paperwork, for example). Behind the auth engine's login.
      class ReceiptsController < ApplicationController
        self.area = :support

        before_action :set_order

        def show
          return if @order.receipt_available?

          redirect_to admin_order_path(@order), alert: "A receipt can only be made once the payment has been taken."
        end

        def email
          unless @order.receipt_available?
            return redirect_to(admin_order_path(@order), alert: "A receipt can only be made once the payment has been taken.")
          end
          if @order.customer_email.blank?
            return redirect_to(admin_order_receipt_path(@order), alert: "This order has no email address.")
          end
          unless MailSetup.configured? && MailSetup.from_address.present?
            return redirect_to(admin_order_receipt_path(@order), alert: "This site cannot send email yet. Print the receipt instead.")
          end

          ReceiptMailer.receipt(@order).deliver_now
          redirect_to admin_order_receipt_path(@order), notice: "Receipt emailed to #{@order.customer_email}."
        rescue StandardError => e
          Rails.logger&.error("[parallex_cms commerce] receipt email failed: #{e.class}: #{e.message}")
          redirect_to admin_order_receipt_path(@order), alert: "The email could not be sent (#{e.class}). Print the receipt instead."
        end

        private

        def set_order
          @order = Order.includes(:order_items).find(params[:order_id])
        end
      end
    end
  end
end
