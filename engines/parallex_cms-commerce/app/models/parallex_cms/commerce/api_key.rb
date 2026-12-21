# frozen_string_literal: true

require "digest"

module ParallexCms
  module Commerce
    # A secret an outside service sends as `Authorization: Bearer <key>`. Only a SHA-256 fingerprint
    # is kept, so the key itself can be shown once, when it is made, and never again.
    class ApiKey < ApplicationRecord
      PREFIX = "pcms_"

      attr_reader :plain_token

      validates :name, presence: true, length: { maximum: 80 }

      before_validation :make_token, on: :create

      scope :active, -> { where(revoked_at: nil) }

      def self.digest(token) = Digest::SHA256.hexdigest(token.to_s)

      # The key for a request, or nil. Keys that were revoked never match.
      def self.authenticate(token)
        token = token.to_s.strip
        return nil unless token.start_with?(PREFIX) && token.length < 200

        active.find_by(token_digest: digest(token))
      end

      def revoke! = update!(revoked_at: Time.current)

      def revoked? = revoked_at.present?

      # Shown in the list so the owner can tell keys apart without seeing a secret.
      def hint = "#{PREFIX}…#{token_hint}"

      def touch_used!
        update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < 5.minutes.ago
      end

      private

      def make_token
        return if token_digest.present?

        @plain_token = "#{PREFIX}#{SecureRandom.urlsafe_base64(32)}"
        self.token_digest = self.class.digest(@plain_token)
        self.token_hint = @plain_token.last(4)
      end
    end
  end
end
