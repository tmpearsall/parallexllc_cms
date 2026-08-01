# frozen_string_literal: true

module OsparnaCms
  module Auth
    class Session < ApplicationRecord
      self.table_name_prefix = "osparna_cms_auth_"

      belongs_to :user, class_name: "OsparnaCms::Auth::User"
    end
  end
end
