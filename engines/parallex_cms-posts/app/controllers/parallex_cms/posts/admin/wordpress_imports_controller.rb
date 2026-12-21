# frozen_string_literal: true

require "parallex_cms/posts/wordpress_import"

module ParallexCms
  module Posts
    module Admin
      # Bring posts (and pages) over from a WordPress export file. Shows what it found, then saves on a second step.
      class WordpressImportsController < ApplicationController
        def new; end

        def preview
          @xml = uploaded
          @import = WordPressImport.new(@xml)
          return render(:new, status: :unprocessable_entity, locals: { problem: @import.fatal }) if @import.fatal

          @counts = @import.counts
        end

        def create
          import = WordPressImport.new(params[:xml].to_s)
          return redirect_to(new_admin_wordpress_import_path, alert: import.fatal) if import.fatal

          @done = import.import!
          @notes = import.notes.first(40)
          render :done
        end

        private

        def uploaded
          file = params[:file]
          text = file.respond_to?(:read) ? file.read(WordPressImport::MAX_BYTES + 1).to_s : ""
          text.dup.force_encoding("UTF-8").scrub
        end
      end
    end
  end
end
