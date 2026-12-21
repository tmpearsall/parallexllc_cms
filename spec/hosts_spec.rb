# frozen_string_literal: true

RSpec.describe ParallexCms::Hosts do
  it "offers render, docker and other, and no host is assumed" do
    expect(described_class::NAMES).to eq(%w[render docker other])
    expect(described_class.valid?("fly")).to be(false)
    expect(described_class.valid?("")).to be(false)
    expect(described_class.normalize("  Docker ")).to eq("docker")
  end

  it "has a label for every host" do
    expect(described_class::LABELS.keys).to match_array(described_class::NAMES)
  end

  it "only mentions Render in the steps for the render host" do
    %w[docker other].each do |host|
      text = described_class.final_steps(host, domain: "shop.test", app_name: "shop", secrets: ["STRIPE_SECRET_KEY"])
      expect(text).not_to match(/render/i)
      expect(text).to include("shop.test")
    end
    expect(described_class.final_steps("render", domain: "shop.test", app_name: "shop")).to include("render.yaml")
  end

  it "lists the engine secrets for docker and other hosts, never a value" do
    %w[docker other].each do |host|
      text = described_class.final_steps(host, domain: "shop.test", app_name: "shop",
                                               secrets: %w[STRIPE_SECRET_KEY STRIPE_WEBHOOK_SECRET])
      expect(text).to include("STRIPE_SECRET_KEY", "STRIPE_WEBHOOK_SECRET", "SECRET_KEY_BASE", "RAILS_MASTER_KEY")
    end
  end

  it "says the domain step is the buyer's own" do
    expect(described_class.final_steps("other", domain: "shop.test", app_name: "shop")).to include("registrar")
  end
end

RSpec.describe ParallexCms::AppGenerator do
  def build(host)
    described_class.new(app_name: "x", engines: [], path: Dir.tmpdir, domain: "shop.test", host: host)
  end

  it "refuses a host it does not know, before generating anything" do
    expect { build("fly").call }.to raise_error(ParallexCms::Error, /Unknown host "fly"/)
  end

  it "refuses a missing domain" do
    gen = described_class.new(app_name: "x", engines: [], path: Dir.tmpdir, domain: "", host: "docker")
    expect { gen.call }.to raise_error(ParallexCms::Error, /Missing --domain/)
  end
end
