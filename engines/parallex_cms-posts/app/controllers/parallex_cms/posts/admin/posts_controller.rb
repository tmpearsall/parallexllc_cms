# frozen_string_literal: true

module ParallexCms
  module Posts
    module Admin
      class PostsController < ApplicationController
        before_action :set_post, only: %i[edit update destroy publish unpublish]

        def index
          @posts = Post.order(updated_at: :desc)
        end

        def new
          @post = Post.new(title: params[:title].to_s.first(200))
        end

        def create
          @post = Post.new(post_params)
          if @post.save
            redirect_to edit_admin_post_path(@post), notice: "Saved as a draft."
          else
            render :new, status: :unprocessable_entity
          end
        end

        def edit; end

        def update
          if @post.update(post_params)
            redirect_to edit_admin_post_path(@post), notice: "Saved."
          else
            render :edit, status: :unprocessable_entity
          end
        end

        def publish
          @post.publish!
          redirect_to admin_posts_path, notice: "Published."
        end

        def unpublish
          @post.unpublish!
          redirect_to admin_posts_path, notice: "Back to a draft. The public can no longer see it."
        end

        def destroy
          @post.destroy!
          redirect_to admin_posts_path, notice: "Deleted."
        end

        private

        def set_post
          @post = Post.find_by!(slug: params[:id])
        end

        def post_params
          params.require(:post).permit(:title, :slug, :summary, :body, :author, :cover_image)
        end
      end
    end
  end
end
