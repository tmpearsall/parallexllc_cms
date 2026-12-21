atom_feed(language: "en-US", url: feed_url(format: :atom), root_url: root_url) do |feed|
  feed.title "Blog"
  feed.updated @posts.first&.updated_at || Time.current

  @posts.each do |post|
    feed.entry(post, url: post_url(post.slug), published: post.published_at, updated: post.updated_at) do |entry|
      entry.title post.title
      entry.content sanitize(post.body.to_s), type: "html"
      entry.summary post.summary if post.summary.present?
      entry.author { |author| author.name post.author } if post.author.present?
    end
  end
end
