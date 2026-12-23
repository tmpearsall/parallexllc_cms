# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      # Who the site is, at /manage/identity: the tagline, the logo and the favicon. The name, phone and address
      # are on Business details.
      class IdentityController < ApplicationController
        before_action { @setting = Setting.current }
        before_action :require_upgrade

        def show; end

        def update
          problems = []
          @setting.tagline = params.dig(:setting, :tagline)
          if @setting.has_attribute?(:show_name_with_logo)
            @setting.show_name_with_logo = params.dig(:setting, :show_name_with_logo) == "1"
          end
          { logo: "Logo", favicon: "Favicon" }.each do |kind, label|
            if params[:"remove_#{kind}"] == "1"
              @setting.public_send(:"#{kind}_id=", nil)
            elsif (upload = params[:"#{kind}_file"]).present?
              medium = Medium.new(title: label, alt_text: (params[:logo_alt].to_s.strip.presence if kind == :logo))
              medium.file.attach(upload)
              if medium.save
                @setting.public_send(:"#{kind}_id=", medium.id)
              else
                problems << "#{label}: #{medium.errors.full_messages.to_sentence}"
              end
            end
          end
          if problems.empty? && @setting.save
            redirect_to admin_identity_path, notice: "Saved. It now shows on every page."
          else
            problems.each { |problem| @setting.errors.add(:base, problem) }
            render :show, status: :unprocessable_entity
          end
        end

        private

        def require_upgrade
          return if Setting.column_names.include?("tagline")

          render html: helpers.tag.main {
            helpers.safe_join([helpers.tag.h1("Site identity"),
                               helpers.tag.p("This site needs an upgrade first. Run bin/rails generate parallex_cms:pages:upgrade and then bin/rails db:migrate.")])
          }, layout: true
        end
      end
    end
  end
end
