# frozen_string_literal: true

require "net/http"
require "uri"
require "resolv"
require "ipaddr"

module ParallexCms
  module Commerce
    # Fetches one picture from a web address, for a catalog sheet that gives photo links. Careful on purpose:
    # the address comes from a spreadsheet, so only https, never a private or local address, a few redirects at
    # most, a size limit, and only picture types.
    class PhotoFetcher
      class Error < StandardError; end

      Photo = Struct.new(:io, :filename, :content_type)

      TYPES = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp", "image/gif" => "gif" }.freeze
      MAX_BYTES = 10 * 1024 * 1024
      MAX_REDIRECTS = 3
      TIMEOUT = 15

      def self.fetch(url) = new.fetch(url)

      def fetch(url, redirects = 0)
        uri = checked_uri(url)
        response = request(uri)
        case response
        when Net::HTTPSuccess then photo_from(response, uri)
        when Net::HTTPRedirection
          raise Error, "too many redirects" if redirects >= MAX_REDIRECTS

          fetch(URI.join(uri.to_s, response["location"].to_s).to_s, redirects + 1)
        else raise Error, "the server answered #{response.code}"
        end
      rescue Timeout::Error, SystemCallError, SocketError, OpenSSL::SSL::SSLError => e
        raise Error, "could not be reached (#{e.class.name.split('::').last})"
      end

      # Only https to a public address. Public so a spec can check the rule without the network.
      def checked_uri(url)
        uri = URI.parse(url.to_s.strip)
        raise Error, "must be an https:// address" unless uri.is_a?(URI::HTTPS) && uri.host.present?

        addresses = Resolv.getaddresses(uri.host)
        raise Error, "the address #{uri.host} was not found" if addresses.empty?
        raise Error, "points to a private address" if addresses.any? { |a| private_address?(a) }

        uri
      rescue URI::InvalidURIError
        raise Error, "is not a web address"
      end

      private

      def private_address?(text)
        ip = IPAddr.new(text)
        ip.private? || ip.loopback? || ip.link_local? || ip.to_s == "0.0.0.0" || ip.to_s == "::"
      rescue IPAddr::InvalidAddressError
        true
      end

      def request(uri)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = true
        http.open_timeout = TIMEOUT
        http.read_timeout = TIMEOUT
        http.request(Net::HTTP::Get.new(uri, "User-Agent" => "parallex_cms catalog import", "Accept" => "image/*"))
      end

      def photo_from(response, uri)
        type = response["content-type"].to_s.split(";").first.to_s.strip.downcase
        raise Error, "is not a JPEG, PNG, WebP or GIF picture" unless TYPES.key?(type)

        body = response.body.to_s
        raise Error, "is larger than 10 MB" if body.bytesize > MAX_BYTES
        raise Error, "was empty" if body.empty?

        base = File.basename(uri.path.to_s, ".*").gsub(/[^A-Za-z0-9_-]/, "").presence || "photo"
        Photo.new(StringIO.new(body), "#{base}.#{TYPES[type]}", type)
      end
    end
  end
end
