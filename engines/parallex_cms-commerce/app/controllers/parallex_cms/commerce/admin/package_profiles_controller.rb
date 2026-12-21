# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class PackageProfilesController < ApplicationController
        self.area = :catalog

        include SimpleRecords

        private

        def model = PackageProfile
        def param_key = :package_profile
        def permitted = %i[name length_in width_in height_in weight_oz]
        def list_path = admin_package_profiles_path
      end
    end
  end
end
