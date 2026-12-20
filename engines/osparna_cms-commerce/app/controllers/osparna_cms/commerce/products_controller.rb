# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class ProductsController < ApplicationController
      def index
        @category = params[:category].to_s.presence
        @categories = Product.categories
        @products = Product.active.order(:name)
        @products = @products.where(category: @category) if @category && @categories.include?(@category)
      end

      def show
        @product = Product.active.find(params[:id])
      end
    end
  end
end
