# frozen_string_literal: true

module ParallexCms
  module Auth
    class Session < ApplicationRecord
      self.table_name_prefix = "parallex_cms_auth_"

      belongs_to :user, class_name: "ParallexCms::Auth::User"
    end
  end
end
