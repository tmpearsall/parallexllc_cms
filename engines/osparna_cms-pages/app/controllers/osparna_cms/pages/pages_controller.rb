# frozen_string_literal: true

module OsparnaCms
  module Pages
    class PagesController < ApplicationController
      def home
        @page = Page.home_page
        return render(:no_home, status: :ok) unless @page

        render :show
      end

      def show
        @page = Page.published.find_by!(slug: params[:slug])
        redirect_to "/", status: :moved_permanently if @page.home?
        render :show unless performed?
      end
    end
  end
end
