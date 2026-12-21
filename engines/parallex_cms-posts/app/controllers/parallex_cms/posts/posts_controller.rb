# frozen_string_literal: true

module ParallexCms
  module Posts
    # The public side: only published posts, never a draft.
    class PostsController < ApplicationController
      def index
        @posts = Post.published.newest_first
      end

      def show
        @post = Post.published.find_by!(slug: params[:slug])
      end

      def feed
        @posts = Post.published.newest_first.limit(20)
        respond_to { |format| format.atom }
      end
    end
  end
end
