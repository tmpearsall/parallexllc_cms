# frozen_string_literal: true

module ParallexCms
  module Posts
    # A thing the owner might write about. Ideas wait in an inbox until she turns one into a post.
    class Idea < ApplicationRecord
      self.table_name_prefix = "parallex_cms_posts_"

      STATUSES = %w[new drafted used dismissed].freeze

      belongs_to :post, class_name: "ParallexCms::Posts::Post", optional: true

      validates :title, presence: true, length: { maximum: 200 }
      validates :notes, length: { maximum: 4000 }
      validates :status, inclusion: { in: STATUSES }

      scope :waiting, -> { where(status: "new").order(:created_at) }
    end
  end
end
