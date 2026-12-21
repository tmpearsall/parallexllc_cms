# frozen_string_literal: true

module ParallexCms
  module Commerce
    class ProductsController < ApplicationController
      def index
        @categories = Product.categories
        # "Wigs" also lists what is in "Wigs > Short wigs".
        @parents = @categories.map { |name| name.split(" > ").first }.uniq
        @category = params[:category].to_s.presence
        @category = nil unless @category && (@categories.include?(@category) || @parents.include?(@category))
        @tag = params[:tag].to_s.presence
        @products = Product.active.order(:name)
        if @category
          like = "#{Product.sanitize_sql_like(@category)} > %"
          @products = @products.where("category = ? OR category LIKE ?", @category, like)
        end
        @products = @products.select { |product| Array(product.try(:tags)).include?(@tag) } if @tag
      end

      def show
        @product = Product.active.find(params[:id])
        @reviews = @product.respond_to?(:reviews) ? @product.reviews.approved.limit(50) : []
      end
    end
  end
end
