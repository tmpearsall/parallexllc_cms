# frozen_string_literal: true

module ParallexCms
  module Commerce
    # The public "Request a quote" page. Anyone can send one; nothing is charged.
    class QuoteRequestsController < ApplicationController
      # A person sends a handful at most. This is for scripts that fill the form over and over.
      rate_limit to: 5, within: 1.hour, only: :create,
                 with: -> { redirect_to quote_path, alert: "That is a lot of requests from one place. Please try again later." }

      # A shop that has not run the upgrade has no table for these yet, so the page does not exist.
      before_action { head :not_found unless QuoteRequest.table_exists? }

      # A link from a product page can fill in the item, material and colors the buyer had picked.
      def new
        @quote_request = QuoteRequest.new(prefill_params)
      end

      def create
        # A real person never sees the hidden "website" box, so anything in it is a script. Say thanks
        # and save nothing, so the script learns nothing.
        return redirect_to(quote_thanks_path) if params[:website].present?

        @quote_request = QuoteRequest.new(quote_params)
        if @quote_request.save
          OwnerNotifier.notify(:new_quote_request, @quote_request)
          flash[:quote_email] = @quote_request.email
          redirect_to quote_thanks_path
        else
          render :new, status: :unprocessable_entity
        end
      end

      def thanks
        @email = flash[:quote_email]
      end

      private

      def quote_params
        params.require(:quote_request).permit(*QuoteRequest.fields_for(QuoteRequest::FIELDS))
      end

      def prefill_params
        return {} unless params[:quote_request].respond_to?(:permit)

        params[:quote_request].permit(*QuoteRequest.fields_for(QuoteRequest::PREFILL)).to_h
      end
    end
  end
end
