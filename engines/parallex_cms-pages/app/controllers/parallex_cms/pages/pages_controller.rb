# frozen_string_literal: true

module ParallexCms
  module Pages
    class PagesController < ApplicationController
      def home
        @page = Page.home_page
        return render(:no_home, status: :ok) unless @page

        render :show
      end

      def show
        @page = Page.find_public(params[:path]) || raise(ActiveRecord::RecordNotFound)
        return redirect_to(@page.link_url, allow_other_host: true) if @page.link?

        redirect_to "/", status: :moved_permanently if @page.home?
        render :show unless performed?
      end
    end
  end
end
