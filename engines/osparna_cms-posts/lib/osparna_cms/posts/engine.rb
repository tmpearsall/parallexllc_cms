# frozen_string_literal: true

module OsparnaCms
  module Posts
    # isolate_namespace keeps routes, helpers and models under OsparnaCms::Posts:: and
    # (via table_name_prefix) in its own osparna_cms_posts_* table, so mounting this can
    # never collide with a host app's own `posts` table.
    class Engine < ::Rails::Engine
      isolate_namespace OsparnaCms::Posts
    end
  end
end
