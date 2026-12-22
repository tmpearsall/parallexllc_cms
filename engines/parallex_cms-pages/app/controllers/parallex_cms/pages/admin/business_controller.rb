# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      # The business's address, phone and opening hours, at /manage/business.
      class BusinessController < ApplicationController
        FIELDS = %i[business_name business_type phone street city region postal_code hours_note area_served].freeze
        HOURS_FIELDS = Setting::DAYS.flat_map { |key, _, _| [:"hours_#{key}_opens", :"hours_#{key}_closes"] }.freeze

        before_action { @setting = Setting.current }
        before_action :require_upgrade

        def show; end

        def update
          if @setting.update(params.require(:setting).permit(*FIELDS, *HOURS_FIELDS))
            redirect_to admin_business_path, notice: "Saved. It now shows on every page."
          else
            render :show, status: :unprocessable_entity
          end
        end

        private

        # A site installed before this existed needs the upgrade first.
        def require_upgrade
          return if Setting.column_names.include?("business_name")

          render html: helpers.tag.main {
            helpers.safe_join([helpers.tag.h1("Business details"),
                               helpers.tag.p("This site needs an upgrade first. Run bin/rails generate parallex_cms:pages:upgrade and then bin/rails db:migrate.")])
          }, layout: true
        end
      end
    end
  end
end
