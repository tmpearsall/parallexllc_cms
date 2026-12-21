# frozen_string_literal: true

module ParallexCms
  module TryOn
    class GenerationsController < ApplicationController
      def new
        @items = Item.all.order(:name)
      end

      def create
        item = Item.find(params[:item_id])

        result = GeminiClient.call(
          person_io: params[:photo].tempfile,
          person_mime: params[:photo].content_type,
          item_io: StringIO.new(item.photo.download),
          item_mime: item.photo.content_type
        )

        if result.error
          render json: { error: result.error }, status: :unprocessable_entity
        else
          render json: { image: result.image_data_url }
        end
      end
    end
  end
end
