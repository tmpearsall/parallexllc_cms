# frozen_string_literal: true

module ParallexCms
  module Posts
    # Asks the AI for a first draft of a post, or for ideas. A draft is only ever saved as a draft:
    # nothing here publishes anything, and the owner is told plainly that a computer wrote it.
    class AiDrafter
      ALLOWED_TAGS = %w[p h2 h3 ul ol li strong em a br blockquote].freeze

      RULES = <<~TEXT.freeze
        You help the owner of a small business write posts for her own website blog.
        Write in plain, warm, short sentences, in the first person as the owner. Aim for 250 to 450 words.
        Use only facts the owner gave you. Never invent prices, dates, names, results, testimonials, or numbers.
        Where a real detail is needed and you do not have it, put it in square brackets, like [the price], so she can fill it in.
        Make no medical, legal or financial claims. Be kind and respectful to everyone who might read it.
        Reply with the title on the first line as "TITLE: ...", then a line with three dashes, then the post as simple HTML
        using only <p>, <h2>, <ul>, <li>, <strong> and <em>. No other text.
      TEXT

      def initialize(setting = Setting.current)
        @setting = setting
      end

      # Turns an idea into a draft Post. Returns the post; raises AiClient::Error with a friendly message.
      def draft_from(idea)
        guard!
        text = AiClient.complete(system: system_prompt, user: "Idea: #{idea.title}\nNotes from the owner: #{idea.notes.presence || '(none)'}")
        title, body = parse(text)
        post = Post.create!(title: title.presence || idea.title, body: body, status: "draft", ai_drafted: true, slug: unique_slug(title.presence || idea.title))
        idea.update!(status: "drafted", post_id: post.id)
        post
      end

      # Asks for a handful of fresh ideas and saves them in the inbox. Returns the ideas made.
      def suggest_ideas(count: 5)
        guard!
        user = "Give me #{count} ideas for new posts. One per line, as: Title | one sentence about what to cover. No numbering, no other text."
        text = AiClient.complete(system: system_prompt, user: user, max_tokens: 800)
        existing = Idea.pluck(:title).map { |title| title.downcase.strip }
        text.lines.filter_map do |line|
          title, note = line.strip.sub(/\A[-*\d.\s]+/, "").split("|", 2).map { |part| part.to_s.strip }
          next if title.blank? || existing.include?(title.downcase)

          existing << title.downcase
          Idea.create!(title: title.first(200), notes: note.to_s.first(1000))
        end.first(count)
      end

      private

      def guard!
        raise AiClient::Error, "The writing helper is not set up on this site yet." unless AiClient.available?
        raise AiClient::Error, "The writing helper has been used a lot today. Try again tomorrow." unless @setting.use_ai_call!
      end

      def system_prompt
        parts = [RULES]
        parts << "How this business sounds and who it writes for: #{@setting.voice_notes}" if @setting.voice_notes.present?
        titles = Post.published.newest_first.limit(10).pluck(:title)
        parts << "Recent post titles, so you do not repeat them: #{titles.join('; ')}" if titles.any?
        parts.join("\n\n")
      end

      def parse(text)
        head, body = text.split(/^\s*-{3,}\s*$/, 2)
        title = head.to_s[/TITLE:\s*(.+)/i, 1].to_s.strip.delete_prefix("\"").delete_suffix("\"")
        body = text if body.blank?
        [title.first(200), clean(body.to_s.strip)]
      end

      def clean(html)
        ActionController::Base.helpers.sanitize(html, tags: ALLOWED_TAGS, attributes: %w[href])
      end

      def unique_slug(title)
        base = title.to_s.parameterize.presence || "post"
        slug = base
        slug = "#{base}-#{SecureRandom.hex(2)}" while Post.exists?(slug: slug) || Post::RESERVED_SLUGS.include?(slug)
        slug
      end
    end
  end
end
