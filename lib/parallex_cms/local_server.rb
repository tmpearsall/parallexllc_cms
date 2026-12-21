# frozen_string_literal: true

require "socket"
require "uri"

module ParallexCms
  # A very small web server, made only for LocalApp, using nothing but Ruby's own socket library.
  # It listens on this computer only (127.0.0.1), refuses requests that name any other host (which
  # blocks other websites from steering your browser into it), and caps the size of what it reads.
  class LocalServer
    MAX_BODY = 64 * 1024
    REASONS = { 200 => "OK", 303 => "See Other", 400 => "Bad Request", 403 => "Forbidden", 404 => "Not Found", 413 => "Payload Too Large" }.freeze

    attr_reader :port

    def initialize(app, port: 4567)
      @app = app
      @server = TCPServer.new("127.0.0.1", port)
      @port = @server.addr[1]
      @stopped = false
    end

    def url = "http://127.0.0.1:#{port}/"

    def run
      until @stopped
        client = begin
          @server.accept
        rescue IOError, Errno::EBADF
          break
        end
        Thread.new(client) { |socket| serve(socket) }
      end
    end

    def stop
      @stopped = true
      @server.close unless @server.closed?
    end

    private

    def serve(socket)
      line = socket.gets("\n", 4096).to_s
      method, target, = line.split(" ")
      headers = {}
      while (header = socket.gets("\n", 8192)) && header != "\r\n" && header != "\n"
        key, value = header.split(":", 2)
        headers[key.to_s.strip.downcase] = value.to_s.strip
      end
      return respond(socket, 400, {}, "Bad request") unless method && target
      return respond(socket, 403, {}, "Not allowed") unless allowed_host?(headers["host"])

      length = headers["content-length"].to_i
      return respond(socket, 413, {}, "Too large") if length > MAX_BODY

      body = length.positive? ? socket.read(length).to_s : ""
      uri = URI.parse(target)
      params = URI.decode_www_form(method == "POST" ? body : uri.query.to_s).each_with_object({}) do |(key, value), all|
        if key.end_with?("[]") then (all[key.chomp("[]")] ||= []) << value else all[key] = value end
      end
      status, response_headers, response_body = @app.call(method, uri.path, params)
      respond(socket, status, response_headers, response_body)
    rescue StandardError
      respond(socket, 400, {}, "Bad request") rescue nil
    ensure
      socket.close unless socket.closed?
    end

    def allowed_host?(host)
      [%W[127.0.0.1:#{port}], %W[localhost:#{port}]].flatten.include?(host.to_s.downcase)
    end

    def respond(socket, status, headers, body)
      body = body.to_s
      lines = ["HTTP/1.1 #{status} #{REASONS.fetch(status, 'OK')}"]
      lines << "content-type: text/plain" unless headers.key?("content-type") || headers.key?("location")
      headers.each { |k, v| lines << "#{k}: #{v}" }
      lines << "content-length: #{body.bytesize}" << "connection: close" << "cache-control: no-store" <<
        "x-frame-options: DENY" << "content-security-policy: default-src 'self'; style-src 'self'; frame-ancestors 'none'"
      socket.write(lines.join("\r\n") + "\r\n\r\n" + body)
    end
  end
end
