# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class CartsController < ApplicationController
      def show
        @cart = current_cart
      end
    end
  end
end
