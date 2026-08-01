# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class ProductsController < ApplicationController
      def index
        @products = Product.active.order(:name)
      end

      def show
        @product = Product.active.find(params[:id])
      end
    end
  end
end
