# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A pair of materials that can be joined in one piece, such as Wood and PLA. The pair works both ways. A material
    # joins only with itself unless the owner lists a pair. The names are the same words the color map uses.
    class MaterialJoin < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      validates :source, :joins_with, presence: true, length: { maximum: 60 }
      validate :two_different_materials
      validate :pair_is_new

      before_validation { self.source = source.to_s.squish; self.joins_with = joins_with.to_s.squish }

      # The materials that join with this one, in the words the owner used. Empty when none do.
      def self.partners(material)
        name = material.to_s.squish
        return [] if name.empty? || !table_exists?

        where("LOWER(source) = :m OR LOWER(joins_with) = :m", m: name.downcase).order(:id).map do |row|
          row.source.casecmp?(name) ? row.joins_with : row.source
        end.uniq(&:downcase)
      end

      def to_s
        "#{source} with #{joins_with}"
      end

      private

      def two_different_materials
        errors.add(:joins_with, "must be a different material") if source.casecmp?(joins_with)
      end

      def pair_is_new
        return if source.blank? || joins_with.blank?

        clash = self.class.where.not(id: id).where("(LOWER(source) = :a AND LOWER(joins_with) = :b) OR (LOWER(source) = :b AND LOWER(joins_with) = :a)",
                                                   a: source.downcase, b: joins_with.downcase)
        errors.add(:base, "#{source} and #{joins_with} are already listed") if clash.exists?
      end
    end
  end
end
