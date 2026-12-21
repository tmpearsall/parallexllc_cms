# frozen_string_literal: true

require "net/http"
require "json"

module ParallexCms
  module Posts
    # One call to the Claude API. The key comes from the site's environment (ANTHROPIC_API_KEY), set
    # by whoever runs the site. It is never stored in the database or logged.
    module AiClient
      class Error < StandardError; end

      ENDPOINT = URI("https://api.anthropic.com/v1/messages")
      DEFAULT_MODEL = "claude-sonnet-5-5"

      def self.key = ENV["ANTHROPIC_API_KEY"].to_s.strip

      def self.available? = key != ""

      def self.model = ENV["POSTS_AI_MODEL"].to_s.strip.presence || DEFAULT_MODEL

      # Returns the text of the answer. Raises Error with a message that is safe to show the owner.
      def self.complete(system:, user:, max_tokens: 2000)
        raise Error, "The writing helper is not set up on this site yet." unless available?

        request = Net::HTTP::Post.new(ENDPOINT)
        request["x-api-key"] = key
        request["anthropic-version"] = "2023-06-01"
        request["content-type"] = "application/json"
        request.body = JSON.generate(model: model, max_tokens: max_tokens, system: system,
                                     messages: [{ role: "user", content: user }])

        response = Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 8, read_timeout: 90) do |http|
          http.request(request)
        end
        unless response.is_a?(Net::HTTPSuccess)
          Rails.logger&.error("[parallex_cms posts] AI request answered #{response.code}")
          raise Error, "The writing helper could not be reached (error #{response.code}). Try again in a few minutes."
        end

        parsed = JSON.parse(response.body)
        text = Array(parsed["content"]).filter_map { |block| block["text"] if block["type"] == "text" }.join("\n").strip
        raise Error, "The writing helper sent back nothing. Try again." if text.empty?

        text
      rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError, JSON::ParserError => e
        Rails.logger&.error("[parallex_cms posts] AI request failed: #{e.class}")
        raise Error, "The writing helper could not be reached. Try again in a few minutes."
      end
    end
  end
end
