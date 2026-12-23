# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class ProductsController < ApplicationController
        self.area = :catalog

        before_action :set_product, only: %i[edit update]

        def index
          @products = Product.includes(:variants).order(:name)
        end

        def new
          @product = Product.new(active: true)
        end

        def create
          @product = Product.new(product_params)
          if @product.save
            attach_photos
            # Every product needs at least one variant row to be buyable, even a bare one.
            @product.variants.create!(first_option_params)
            if @product.try(:made_to_order)
              redirect_to admin_products_path, notice: "Saved. It is for sale now."
            else
              redirect_to edit_admin_product_path(@product), notice: "Saved. Set the stock below so people can buy it."
            end
          else
            render :new, status: :unprocessable_entity
          end
        end

        def edit; end

        def update
          if @product.update(product_params)
            attach_photos
            redirect_to edit_admin_product_path(@product), notice: "Saved."
          else
            render :edit, status: :unprocessable_entity
          end
        end

        private

        def set_product
          @product = Product.find(params[:id])
        end

        def product_params
          permitted = %i[name brand description price_dollars personalization personalization_prompt personalization_choices_text active]
          permitted << :try_on_enabled if Product.column_names.include?("try_on_enabled")
          permitted << :supplier if Product.column_names.include?("supplier")
          permitted << :supply
          permitted.push(:package_profile_id, :product_type, :weight_oz, :taxable, :external_url, :tags_text, :download) if Product.column_names.include?("package_profile_id")
          permitted << :category_path if Product.column_names.include?("category")
          permitted << :return_rule_id if Product.column_names.include?("return_rule_id")
          permitted << :materials_text if Product.column_names.include?("materials_offered")
          permitted.push(:lead_days_min, :lead_days_max) if Product.column_names.include?("lead_days_min")
          permitted.push(:meta_title, :meta_description, :photo_alt) if Product.column_names.include?("meta_title")
          params.require(:product).permit(*permitted)
        end

        # The first option on the new-product form. Anything left blank falls back to a bare, 0-stock option.
        def first_option_params
          option = params.fetch(:option, {}).permit(*Variant::OPTION_FIELDS, :sku, :stock_quantity, :price_dollars)
          option[:stock_quantity] = option[:stock_quantity].presence || 0
          option
        end

        def attach_photos
          files = Array(params.dig(:product, :photos)).reject(&:blank?)
          @product.photos.attach(files) if files.any?
        end
      end
    end
  end
end
