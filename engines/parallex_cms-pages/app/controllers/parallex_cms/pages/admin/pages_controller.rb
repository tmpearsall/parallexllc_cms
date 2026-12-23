# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      class PagesController < ApplicationController
        before_action :set_page, only: %i[edit update destroy publish unpublish]

        def index
          @rows = Page.tree
        end

        def new
          @page = Page.new(position: Page.count + 1)
        end

        def create
          @page = Page.new(page_params)
          if @page.save
            redirect_to edit_admin_page_path(@page), notice: "Saved as a draft. Publish it when it is ready."
          else
            render :new, status: :unprocessable_entity
          end
        end

        def edit; end

        def update
          if @page.update(page_params)
            redirect_to edit_admin_page_path(@page), notice: "Saved."
          else
            render :edit, status: :unprocessable_entity
          end
        end

        def publish
          @page.publish!
          redirect_to admin_pages_path, notice: "Published."
        end

        def unpublish
          @page.unpublish!
          redirect_to admin_pages_path, notice: "Back to a draft. The public can no longer see it."
        end

        def destroy
          if @page.destroy
            redirect_to admin_pages_path, notice: "Deleted."
          else
            redirect_to admin_pages_path, notice: "Not deleted. Move or delete its sub-pages first."
          end
        end

        private

        def set_page
          @page = Page.find(params[:id])
        end

        def page_params
          params.require(:page).permit(:title, :slug, :body, :meta_description, :show_in_menu, :menu_label, :position, :home,
            :parent_id, :meta_title, :layout, :show_title, :social_image_id, *(%i[link_url] & Page.column_names.map(&:to_sym)))
        end
      end
    end
  end
end
