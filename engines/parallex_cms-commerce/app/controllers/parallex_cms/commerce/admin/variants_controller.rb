# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class VariantsController < ApplicationController
        self.area = :catalog

        before_action :set_product

        def create
          variant = @product.variants.new(variant_params)
          if variant.save
            redirect_to edit_admin_product_path(@product), notice: "Added."
          else
            redirect_to edit_admin_product_path(@product), alert: variant.errors.full_messages.to_sentence
          end
        end

        def update
          variant = @product.variants.find(params[:id])
          if variant.update(variant_params)
            redirect_to edit_admin_product_path(@product), notice: "Saved."
          else
            redirect_to edit_admin_product_path(@product), alert: variant.errors.full_messages.to_sentence
          end
        end

        def destroy
          @product.variants.find(params[:id]).destroy!
          redirect_to edit_admin_product_path(@product), notice: "Removed."
        rescue ActiveRecord::InvalidForeignKey, ActiveRecord::DeleteRestrictionError
          redirect_to edit_admin_product_path(@product),
            alert: "That option is in someone's cart or order. Set its stock to 0 instead."
        end

        private

        def set_product
          @product = Product.find(params[:product_id])
        end

        def variant_params
          params.require(:variant).permit(*Variant::OPTION_FIELDS, :price_dollars, :sku, :stock_quantity)
        end
      end
    end
  end
end
