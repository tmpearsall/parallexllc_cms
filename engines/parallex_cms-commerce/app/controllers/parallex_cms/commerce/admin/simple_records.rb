# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The list / add / change / remove screens that shipping zones, tax rates and discount codes share.
      # A controller names its model, its permitted fields and where the list lives.
      module SimpleRecords
        extend ActiveSupport::Concern

        included do
          before_action :set_record, only: %i[edit update destroy]
        end

        def index
          @records = scope
        end

        def new
          @record = model.new
        end

        def create
          @record = model.new(record_params)
          if @record.save
            redirect_to list_path, notice: "Saved."
          else
            render :new, status: :unprocessable_entity
          end
        end

        def edit; end

        def update
          if @record.update(record_params)
            redirect_to list_path, notice: "Saved."
          else
            render :edit, status: :unprocessable_entity
          end
        end

        def destroy
          if @record.destroy
            redirect_to list_path, notice: "Removed."
          else
            redirect_to list_path, alert: @record.errors.full_messages.to_sentence
          end
        end

        private

        def set_record
          @record = model.find(params[:id])
        end

        def scope
          model.order(:id)
        end

        def record_params
          params.require(param_key).permit(*permitted)
        end
      end
    end
  end
end
