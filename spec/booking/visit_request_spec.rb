# frozen_string_literal: true

require "support/booking_db"

RSpec.describe ParallexCms::Booking::VisitRequest do
  let(:booking) { ParallexCms::Booking }
  let(:valid) { { name: "Ruth", phone: "703-555-0142", best_times: "Weekday mornings" } }

  it "saves with a name and a phone" do
    request = described_class.create!(valid)
    expect(request.status).to eq("received")
    expect(request.status_label).to eq("New")
  end

  it "saves with a name and only an email" do
    expect(described_class.new(name: "Ruth", email: "ruth@example.test")).to be_valid
  end

  it "needs a name" do
    expect(described_class.new(phone: "703-555-0142")).not_to be_valid
  end

  it "needs some way to reach them" do
    request = described_class.new(name: "Ruth")
    expect(request).not_to be_valid
    expect(request.errors.full_messages.join).to include("phone number or an email")
  end

  it "refuses a phone with too few digits, and a bad email" do
    expect(described_class.new(name: "Ruth", phone: "555-12")).not_to be_valid
    expect(described_class.new(name: "Ruth", email: "not an email")).not_to be_valid
  end

  it "tidies blanks and spaces" do
    request = described_class.create!(name: "  Ruth ", phone: "703-555-0142", email: "  ", notes: "   ")
    expect([request.name, request.email, request.notes]).to eq(["Ruth", nil, nil])
  end

  it "keeps the open ones in the open list" do
    open = described_class.create!(valid)
    booked = described_class.create!(valid.merge(status: :booked))
    done = described_class.create!(valid.merge(status: :done))
    cancelled = described_class.create!(valid.merge(status: :cancelled))
    expect(described_class.open_requests).to contain_exactly(open, booked)
    expect(described_class.done).to contain_exactly(done)
    expect(described_class.cancelled).to contain_exactly(cancelled)
  end

  it "limits the text a visitor can send" do
    expect(described_class.new(valid.merge(notes: "x" * 4_001))).not_to be_valid
  end

  describe "the mode" do
    around do |example|
      saved = ENV["BOOKING_MODE"]
      example.run
    ensure
      saved ? ENV["BOOKING_MODE"] = saved : ENV.delete("BOOKING_MODE")
    end

    it "asks for a call unless the shop chooses exact time slots" do
      ENV.delete("BOOKING_MODE")
      expect(booking.mode).to eq("requests")
      ENV["BOOKING_MODE"] = "Slots"
      expect(booking.mode).to eq("slots")
      ENV["BOOKING_MODE"] = "anything else"
      expect(booking.mode).to eq("requests")
    end
  end

  describe ParallexCms::Booking::OwnerNotifier do
    let(:request) { ParallexCms::Booking::VisitRequest.create!(valid) }
    let(:mailer) { Class.new { def self.new_visit_request(*) = raise("mail is down") } }

    around do |example|
      saved = ENV.values_at("SHOP_OWNER_EMAIL", "SHOP_PHONE")
      %w[SHOP_OWNER_EMAIL SHOP_PHONE].each { |k| ENV.delete(k) }
      example.run
    ensure
      %w[SHOP_OWNER_EMAIL SHOP_PHONE].zip(saved) { |k, v| v ? ENV[k] = v : ENV.delete(k) }
    end

    it "sends nothing when no owner address is set" do
      expect(described_class.notify(request)).to be(false)
    end

    it "reads the owner address and phone from the environment" do
      ENV["SHOP_OWNER_EMAIL"] = "owner@example.test"
      ENV["SHOP_PHONE"] = "703-555-0100"
      expect(described_class.owner_email).to eq("owner@example.test")
      expect(described_class.shop_phone).to eq("703-555-0100")
    end

    it "never raises when the mail server is down" do
      ENV["SHOP_OWNER_EMAIL"] = "owner@example.test"
      stub_const("ParallexCms::Booking::OwnerMailer", mailer)
      expect(described_class.notify(request)).to be(false)
    end
  end
end
