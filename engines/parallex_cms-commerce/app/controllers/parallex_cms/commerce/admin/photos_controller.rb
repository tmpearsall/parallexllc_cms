# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class PhotosController < ApplicationController
        self.area = :catalog

        def destroy
          product = Product.find(params[:product_id])
          product.photos.find(params[:id]).purge
          redirect_to edit_admin_product_path(product), notice: "Photo removed."
        end
      end
    end
  end
end
