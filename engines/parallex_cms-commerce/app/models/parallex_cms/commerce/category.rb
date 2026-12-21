# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A group of products, with one level of sub-groups ("Wigs" then "Short wigs").
    class Category < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      belongs_to :parent, class_name: "ParallexCms::Commerce::Category", optional: true
      has_many :children, class_name: "ParallexCms::Commerce::Category", foreign_key: :parent_id,
                          inverse_of: :parent, dependent: :restrict_with_error

      validates :name, presence: true
      validates :slug, presence: true, uniqueness: { scope: :parent_id }
      validate :one_level_only

      before_validation { self.slug = name.to_s.parameterize if slug.blank? }

      scope :top_level, -> { where(parent_id: nil).order(:position, :name) }

      # "Wigs > Short wigs", made if missing. A blank string gives nil.
      def self.from_path(text)
        names = text.to_s.split(">").map(&:squish).reject(&:empty?).first(2)
        return nil if names.empty?

        parent = nil
        names.each do |name|
          parent = where(parent_id: parent&.id).find_or_create_by!(slug: name.parameterize) { |c| c.name = name }
        end
        parent
      end

      def path_name
        parent ? "#{parent.name} > #{name}" : name
      end

      # This group and the ones under it, for listing a group's products.
      def self_and_child_ids
        [id, *children.pluck(:id)]
      end

      private

      def one_level_only
        errors.add(:parent, "can't be a sub-group already") if parent&.parent_id
        errors.add(:parent, "can't be itself") if parent_id && parent_id == id
        errors.add(:base, "A group with sub-groups can't become a sub-group.") if parent_id && persisted? && children.exists?
      end
    end
  end
end
