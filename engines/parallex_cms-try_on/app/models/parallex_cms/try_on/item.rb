# frozen_string_literal: true

module ParallexCms
  module TryOn
    # A single try-on-able product photo -- a wig, a pair of glasses, a hat. Generalized
    # beyond "wig" specifically (the working prototype this engine was built from) since
    # the same composite-onto-a-photo mechanism applies to anything worn on the head or
    # face; a future client selling something else doesn't need a new engine, just new
    # Items.
    class Item < ApplicationRecord
      self.table_name_prefix = "parallex_cms_try_on_"

      has_one_attached :photo
      validates :name, presence: true
    end
  end
end
