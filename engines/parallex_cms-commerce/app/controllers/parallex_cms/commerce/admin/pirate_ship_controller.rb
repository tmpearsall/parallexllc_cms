# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Hands the orders that are ready to ship to Pirate Ship as a spreadsheet, and takes the tracking
      # numbers back to mark them shipped and tell the customers.
      class PirateShipController < ApplicationController
        self.area = :support

        MAX_BYTES = 1_000_000

        def show
          @ready = PirateShipExport.orders
        end

        def export
          send_data PirateShipExport.new.csv, filename: "orders-to-ship-#{Date.current}.csv", type: "text/csv"
        end

        def preview
          @text = uploaded_text
          return render_show_with_alert("Choose a file or paste some lines first.") if @text.nil?

          @import = TrackingImport.new(@text)
          return render_show_with_alert(@import.fatal) if @import.fatal

          @notify = params[:notify] == "1"
          @mail_available = ShipmentNotice.available?
        end

        def apply
          import = TrackingImport.new(params[:text].to_s)
          return redirect_to(admin_pirate_ship_path, alert: import.fatal) if import.fatal

          shipped = import.apply!
          emailed = params[:notify] == "1" ? shipped.count { |order| ShipmentNotice.deliver(order) } : 0
          message = "Marked #{shipped.size} #{'order'.pluralize(shipped.size)} shipped."
          message += " Emailed #{emailed} #{'customer'.pluralize(emailed)}." if params[:notify] == "1"
          redirect_to admin_pirate_ship_path, notice: message
        end

        private

        def uploaded_text
          file = params[:file]
          text = file.respond_to?(:read) ? file.read(MAX_BYTES + 1).to_s : params[:text].to_s
          return nil if text.strip.empty? || text.bytesize > MAX_BYTES

          text.dup.force_encoding("UTF-8").scrub
        end

        def render_show_with_alert(message)
          @ready = PirateShipExport.orders
          flash.now[:alert] = message
          render :show, status: :unprocessable_entity
        end
      end
    end
  end
end
