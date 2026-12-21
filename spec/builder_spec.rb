# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe ParallexCms::Builder do
  def spec_for(**over)
    ParallexCms::SiteSpec.new(**{ name: "my_site", domain: "mysite.com", host: "other", path: Dir.mktmpdir }.merge(over))
  end

  it "does not run when the spec has problems" do
    result = described_class.new(spec_for(domain: "")).call
    expect(result.ok?).to be(false)
    expect(result.errors.join).to include("domain")
    expect(result.log).to eq([])
  end

  it "refuses to overwrite an existing folder" do
    spec = spec_for
    FileUtils.mkdir_p(spec.app_path)
    result = described_class.new(spec).call
    expect(result.ok?).to be(false)
    expect(result.errors.join).to include("already exists")
  end
end
