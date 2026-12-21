# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "base64"

module ParallexCms
  module TryOn
    # Composites a try-on item's photo onto a person's photo via Gemini's image model.
    # Direct REST call, not the unofficial "google-genai" Ruby gem (0.1.1, unverified
    # interface) -- calls the same endpoint the official JS SDK wraps, so this behaves
    # identically to Hawthorne's original, already-working prototype.
    class GeminiClient
      BASE = "https://generativelanguage.googleapis.com/v1beta/models"
      MODEL = "gemini-2.5-flash-image"

      # Word for word the prompt from the original working prototype -- it was already
      # careful about exactly what should and shouldn't change, and that carefulness is
      # the actual engineering, not something to casually rewrite.
      PROMPT =
        "You are given two images: the first is a photo of a person, the second is a photo of an item " \
        "worn on the head or face (a wig, glasses, a hat) on a mannequin or model. " \
        "Generate a new photorealistic image of the person from the first image wearing the item from " \
        "the second image. Keep the person's face, skin tone, expression, body, clothing, and background " \
        "exactly the same. Only add or replace the relevant feature with the item, fitted naturally to " \
        "their head shape and hairline, matching the original photo's lighting and angle. " \
        "Do not add any text, watermark, or borders."

      Result = Struct.new(:image_data_url, :error, keyword_init: true)

      def self.call(...) = new(...).call

      def initialize(person_io:, person_mime:, item_io:, item_mime:)
        @person_io = person_io
        @person_mime = person_mime
        @item_io = item_io
        @item_mime = item_mime
        @api_key = ENV.fetch("GEMINI_API_KEY") { raise ParallexCms::TryOn::Error, "GEMINI_API_KEY is not set" }
      end

      def call
        uri = URI("#{BASE}/#{MODEL}:generateContent")
        req = Net::HTTP::Post.new(uri)
        req["Content-Type"] = "application/json"
        req["x-goog-api-key"] = @api_key
        req.body = { contents: [{ parts: request_parts }] }.to_json

        res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 60) { |http| http.request(req) }
        parse(res)
      end

      private

      def request_parts
        [
          { text: PROMPT },
          { inlineData: { mimeType: @person_mime, data: Base64.strict_encode64(@person_io.read) } },
          { inlineData: { mimeType: @item_mime, data: Base64.strict_encode64(@item_io.read) } }
        ]
      end

      def parse(res)
        unless res.is_a?(Net::HTTPSuccess)
          return Result.new(error: "Gemini request failed (#{res.code}): #{res.body[0, 300]}")
        end

        body = JSON.parse(res.body)
        parts = body.dig("candidates", 0, "content", "parts") || []
        image_part = parts.find { |p| p["inlineData"] }
        return Result.new(error: parts.find { |p| p["text"] }&.dig("text") || "Model did not return an image.") unless image_part

        inline = image_part["inlineData"]
        Result.new(image_data_url: "data:#{inline['mimeType']};base64,#{inline['data']}")
      rescue JSON::ParserError => e
        Result.new(error: "Could not parse Gemini response: #{e.message}")
      end
    end
  end
end
