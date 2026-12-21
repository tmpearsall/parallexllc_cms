# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "net/http"

RSpec.describe ParallexCms::LocalApp do
  # A builder that pretends: no real build, so the spec stays fast.
  let(:fake_builder) do
    Class.new do
      def initialize(spec) = @spec = spec

      def call
        yield "Writing things"
        ParallexCms::Builder::Result.new(ok: true, app_path: @spec.app_path, log: ["Writing things"], errors: [])
      end
    end
  end
  let(:dir) { Dir.mktmpdir }
  let(:app) { described_class.new(default_path: dir, builder: fake_builder) }
  let(:good) do
    { "token" => app.token, "name" => "my_shop", "domain" => "myshop.com", "host" => "render",
      "engines" => %w[auth pages posts commerce], "admin_email" => "owner@example.test", "path" => dir }
  end

  it "shows the form with presets and every feature" do
    status, _, body = app.call("GET", "/")
    expect(status).to eq(200)
    expect(body).to include("Build a website", "Online shop", "Just pages", "commerce", "Where will it run?")
  end

  it "a preset ticks its features" do
    _, _, body = app.call("GET", "/", "preset" => "shop")
    expect(body).to match(/value="commerce" checked/)
    _, _, body = app.call("GET", "/", "preset" => "simple")
    expect(body).not_to match(/value="commerce" checked/)
  end

  it "refuses a form without the right token" do
    status, = app.call("POST", "/build", good.merge("token" => "wrong"))
    expect(status).to eq(403)
  end

  it "says what is wrong in plain words and keeps what was typed" do
    status, _, body = app.call("POST", "/build", good.merge("domain" => "nope", "engines" => %w[commerce posts]))
    expect(status).to eq(200)
    expect(body).to include("Please fix this first", "domain", "needs the auth feature", "my_shop")
  end

  it "escapes what was typed" do
    _, _, body = app.call("POST", "/build", good.merge("name" => "<script>x</script>"))
    expect(body).not_to include("<script>x")
    expect(body).to include("&lt;script&gt;")
  end

  it "starts a build, shows its progress and the next steps" do
    allow(app).to receive(:start).and_wrap_original { |m, spec, **| m.call(spec, wait: true) }
    status, headers, = app.call("POST", "/build", good)
    expect(status).to eq(303)
    path = headers["location"]
    expect(path).to match(%r{\A/job/[0-9a-f]{12}\z})
    _, _, body = app.call("GET", path)
    expect(body).to include("Your site is built", "bin/rails server", "Writing things", File.join(dir, "my_shop"))
    expect(body).not_to include("http-equiv=\"refresh\"")
  end

  it "shows a failed build kindly" do
    failing = Class.new do
      def initialize(spec) = @spec = spec
      def call = ParallexCms::Builder::Result.new(ok: false, app_path: nil, log: [], errors: ["The build stopped before it finished."])
    end
    bad = described_class.new(default_path: dir, builder: failing)
    job = bad.start(ParallexCms::SiteSpec.new(name: "x_site", domain: "x.com", host: "other", path: dir), wait: true)
    _, _, body = bad.call("GET", "/job/#{job.id}")
    expect(body).to include("The build stopped", "Try again")
  end

  it "answers 404 for anything else" do
    expect(app.call("GET", "/nope").first).to eq(404)
    expect(app.call("GET", "/job/abcdefabcdef").first).to eq(404)
  end
end

RSpec.describe ParallexCms::LocalServer do
  let(:app) { ParallexCms::LocalApp.new(default_path: Dir.tmpdir, builder: ParallexCms::Builder) }
  let(:server) { described_class.new(app, port: 0) }

  around do |example|
    thread = Thread.new { server.run }
    example.run
  ensure
    server.stop
    thread.join(2)
  end

  def get(path, host: nil)
    Net::HTTP.start("127.0.0.1", server.port) do |http|
      request = Net::HTTP::Get.new(path)
      request["Host"] = host if host
      http.request(request)
    end
  end

  it "serves the page on this computer" do
    response = get("/")
    expect(response.code).to eq("200")
    expect(response.body).to include("Build a website")
    expect(response["x-frame-options"]).to eq("DENY")
  end

  it "refuses requests that name some other host" do
    expect(get("/", host: "evil.example").code).to eq("403")
  end

  it "takes a form post and reads checkbox lists" do
    Net::HTTP.start("127.0.0.1", server.port) do |http|
      response = http.post("/build", URI.encode_www_form([["token", "bad"], ["engines[]", "auth"]]))
      expect(response.code).to eq("403")
    end
  end
end
