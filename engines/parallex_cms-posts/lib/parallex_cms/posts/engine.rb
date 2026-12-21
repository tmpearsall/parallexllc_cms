# frozen_string_literal: true

module ParallexCms
  module Posts
    # isolate_namespace keeps routes, helpers and models under ParallexCms::Posts:: and
    # (via table_name_prefix) in its own parallex_cms_posts_* table, so mounting this can
    # never collide with a host app's own `posts` table.
    class Engine < ::Rails::Engine
      isolate_namespace ParallexCms::Posts
    end
  end
end
