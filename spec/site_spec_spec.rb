# frozen_string_literal: true

require "spec_helper"

RSpec.describe ParallexCms::SiteSpec do
  def build(**over)
    described_class.new(**{ name: "my_site", domain: "mysite.com", host: "render", engines: %w[auth posts] }.merge(over))
  end

  it "accepts a complete spec" do
    expect(build.errors).to eq([])
  end

  it "says what is missing in plain words" do
    spec = build(name: "", domain: "nope", host: "")
    expect(spec.errors.size).to eq(3)
    expect(spec.errors.join(" ")).to include("name", "domain", "where the site will run")
  end

  it "rejects unknown features and posts without auth" do
    expect(build(engines: %w[nothing]).errors.join).to include("Unknown feature")
    expect(build(engines: %w[posts]).errors.join).to include("needs the auth feature")
  end

  it "needs auth for pages, and mounts pages last" do
    spec = described_class.new(name: "my_site", domain: "mysite.com", host: "render", engines: %w[pages commerce])
    expect(spec.errors.join).to include("pages feature needs the auth")
    ok = described_class.new(name: "my_site", domain: "mysite.com", host: "render", engines: %w[pages auth])
    expect(ok.errors).to be_empty
  end

  it "puts customer accounts on the command line, and needs commerce" do
    shop = build(engines: %w[commerce], customer_accounts: true)
    expect(shop.errors).to eq([])
    expect(shop.to_argv).to include("--customer-accounts")
    expect(build(customer_accounts: true).errors.join).to include("commerce")
  end

  it "can launch in coming-soon mode, which needs the pages feature" do
    site = build(engines: %w[auth pages], coming_soon: true)
    expect(site.errors).to eq([])
    expect(site.to_argv).to include("--coming-soon")
    expect(build(coming_soon: true).errors.join).to include("pages")
    expect(build(engines: %w[auth pages]).to_argv).not_to include("--coming-soon")
  end

  it "checks the admin email and color" do
    expect(build(admin_email: "bad").errors.join).to include("email address")
    expect(build(palette: "blue").errors.join).to include("hex")
    expect(build(admin_email: "a@b.com", palette: "#4169ff").errors).to eq([])
  end

  it "builds the same arguments the command line takes" do
    argv = build(admin_email: "a@b.com", palette: "4169ff").to_argv
    expect(argv).to eq(["new", "my_site", "--domain", "mysite.com", "--host", "render", "--path", ".",
                        "--with", "auth", "posts", "--admin-email", "a@b.com", "--palette", "#4169ff"])
  end
end
