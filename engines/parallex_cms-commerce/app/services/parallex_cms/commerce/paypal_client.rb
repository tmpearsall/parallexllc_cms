# frozen_string_literal: true

require "net/http"
require "json"
require "securerandom"

module ParallexCms
  module Commerce
    # A small, plain client for PayPal's Orders and Payments APIs (version 2). Nothing here stores a
    # card or a PayPal login: the buyer approves the payment on PayPal's own page.
    #
    # Settings come from environment variables the shop owner sets (never written to a file):
    #   PAYPAL_CLIENT_ID, PAYPAL_CLIENT_SECRET  the "REST API app" keys from developer.paypal.com
    #   PAYPAL_MODE                             "live" for real money. Anything else (or nothing) is PayPal's test sandbox.
    #   PAYPAL_WEBHOOK_ID                       optional: lets PayPal tell the shop a held payment ran out
    class PaypalClient
      # Raised with a plain sentence when PayPal refuses a request or cannot be reached.
      class Error < StandardError; end

      LIVE_URL = "https://api-m.paypal.com"
      SANDBOX_URL = "https://api-m.sandbox.paypal.com"
      CURRENCY = "USD"

      TOKENS = {}
      TOKEN_LOCK = Mutex.new
      private_constant :TOKENS, :TOKEN_LOCK

      def self.configured?(env = ENV)
        env["PAYPAL_CLIENT_ID"].to_s.strip != "" && env["PAYPAL_CLIENT_SECRET"].to_s.strip != ""
      end

      def self.live?(env = ENV)
        env["PAYPAL_MODE"].to_s.strip.casecmp?("live")
      end

      # Whole dollars and cents as PayPal wants them: 1250 -> "12.50".
      def self.money(cents)
        format("%<dollars>d.%<cents>02d", dollars: cents / 100, cents: cents % 100)
      end

      def self.cents(value)
        (BigDecimal(value.to_s) * 100).round.to_i
      end

      def initialize(env: ENV)
        @env = env
      end

      def create_order(body, request_id: SecureRandom.uuid)
        post("/v2/checkout/orders", body, request_id: request_id)
      end

      def get_order(id)
        request(:get, "/v2/checkout/orders/#{path_id(id)}")
      end

      def capture_order(id)
        post("/v2/checkout/orders/#{path_id(id)}/capture", {}, request_id: "capture-order-#{id}")
      end

      def authorize_order(id)
        post("/v2/checkout/orders/#{path_id(id)}/authorize", {}, request_id: "authorize-order-#{id}")
      end

      # Takes money that was held. final_capture frees whatever is left of the hold.
      def capture_authorization(authorization_id, amount_cents, request_id: nil)
        post("/v2/payments/authorizations/#{path_id(authorization_id)}/capture",
             { amount: amount(amount_cents), final_capture: true },
             request_id: request_id || "capture-#{authorization_id}-#{amount_cents}")
      end

      def void_authorization(authorization_id)
        post("/v2/payments/authorizations/#{path_id(authorization_id)}/void", nil, request_id: "void-#{authorization_id}")
      end

      def refund_capture(capture_id, amount_cents, request_id: SecureRandom.uuid)
        post("/v2/payments/captures/#{path_id(capture_id)}/refund", { amount: amount(amount_cents) }, request_id: request_id)
      end

      # True only when PayPal itself says the notification is genuine.
      def verify_webhook(headers:, body:, webhook_id:)
        event = JSON.parse(body)
        result = post("/v1/notifications/verify-webhook-signature", {
                        auth_algo: headers["PAYPAL-AUTH-ALGO"], cert_url: headers["PAYPAL-CERT-URL"],
                        transmission_id: headers["PAYPAL-TRANSMISSION-ID"], transmission_sig: headers["PAYPAL-TRANSMISSION-SIG"],
                        transmission_time: headers["PAYPAL-TRANSMISSION-TIME"], webhook_id: webhook_id, webhook_event: event
                      })
        result["verification_status"] == "SUCCESS"
      rescue JSON::ParserError
        false
      end

      private

      def amount(cents)
        { currency_code: CURRENCY, value: self.class.money(cents) }
      end

      def post(path, body, request_id: nil)
        request(:post, path, body, request_id: request_id)
      end

      # Ids go into a web address, so only the characters PayPal uses in them are let through.
      def path_id(id)
        value = id.to_s
        raise Error, "That is not a PayPal id." unless value.match?(/\A[\w-]{3,100}\z/)

        value
      end

      def base_url
        self.class.live?(@env) ? LIVE_URL : SANDBOX_URL
      end

      def request(method, path, body = nil, request_id: nil)
        uri = URI("#{base_url}#{path}")
        message = (method == :get ? Net::HTTP::Get : Net::HTTP::Post).new(uri)
        message["Authorization"] = "Bearer #{token}"
        message["Accept"] = "application/json"
        message["Content-Type"] = "application/json"
        message["PayPal-Request-Id"] = request_id if request_id
        message.body = JSON.generate(body) unless body.nil?
        parse(send_request(uri, message))
      end

      def send_request(uri, message)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = true
        http.open_timeout = 5
        http.read_timeout = 25
        http.request(message)
      rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
        raise Error, "PayPal could not be reached (#{e.class})."
      end

      def parse(response)
        data = response.body.to_s.strip.empty? ? {} : JSON.parse(response.body)
        return data if response.code.to_i.between?(200, 299)

        raise Error, failure_text(data, response.code)
      rescue JSON::ParserError
        raise Error, "PayPal gave an answer that could not be read (status #{response.code})."
      end

      def failure_text(data, code)
        details = Array(data["details"]).filter_map { |d| d["description"] || d["issue"] }.first
        [data["message"] || data["error_description"] || "PayPal refused the request (status #{code}).", details].compact.join(" ")
      end

      # A token lasts about nine hours. It is kept (per key and mode) until a minute before it runs out.
      def token
        key = [base_url, @env["PAYPAL_CLIENT_ID"]]
        TOKEN_LOCK.synchronize do
          cached = TOKENS[key]
          return cached[:value] if cached && cached[:expires_at] > Time.now + 60

          fresh = fetch_token
          TOKENS[key] = fresh
          fresh[:value]
        end
      end

      def fetch_token
        uri = URI("#{base_url}/v1/oauth2/token")
        message = Net::HTTP::Post.new(uri)
        message.basic_auth(@env["PAYPAL_CLIENT_ID"].to_s.strip, @env["PAYPAL_CLIENT_SECRET"].to_s.strip)
        message["Accept"] = "application/json"
        message.set_form_data("grant_type" => "client_credentials")
        data = parse(send_request(uri, message))
        { value: data.fetch("access_token"), expires_at: Time.now + data.fetch("expires_in", 300).to_i }
      rescue KeyError
        raise Error, "PayPal did not give a sign-in token. Check the PayPal keys."
      end
    end
  end
end
