# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      # The picture library at /manage/media. Upload several at once; each keeps a title and the words a
      # screen reader says for it ("alt text").
      class MediaController < ApplicationController
        def index
          @media = Medium.with_attached_file.newest_first
        end

        def create
          files = Array(params[:files]).reject(&:blank?)
          return redirect_to(admin_media_path, alert: "Choose at least one picture.") if files.empty?

          made = []
          problems = []
          files.each do |file|
            medium = Medium.new(alt_text: params[:alt_text].to_s.strip.presence)
            medium.file.attach(file)
            medium.save ? made << medium : problems << "#{file.original_filename}: #{medium.errors.full_messages.to_sentence}"
          end
          notice = "#{made.size} picture#{'s' unless made.size == 1} added." if made.any?
          redirect_to admin_media_path, notice: notice, alert: problems.presence&.join(" ")
        end

        def update
          medium = Medium.find(params[:id])
          if medium.update(params.require(:medium).permit(:title, :alt_text))
            redirect_to admin_media_path, notice: "Saved."
          else
            redirect_to admin_media_path, alert: medium.errors.full_messages.to_sentence
          end
        end

        def destroy
          medium = Medium.find(params[:id])
          in_use = Page.where(social_image_id: medium.id).count
          if in_use.positive?
            redirect_to admin_media_path, alert: "Not removed: #{in_use} page#{'s' unless in_use == 1} use it as the sharing picture."
          else
            medium.file.purge
            medium.destroy
            redirect_to admin_media_path, notice: "Removed. Pages that already show it will show a missing picture, so check them."
          end
        end
      end
    end
  end
end
