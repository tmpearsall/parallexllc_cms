# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe "commerce shopper accounts" do
  let(:commerce) { ParallexCms::Commerce }

  def order(email, session)
    commerce::Order.create!(customer_email: email, stripe_checkout_session_id: session, total_cents: 100, status: :paid)
  end

  it "finds a shopper's orders by her email, whatever the capitals or spaces" do
    mine = order("Pat@Example.test", "cs_1")
    order("other@example.test", "cs_2")
    expect(commerce::Order.for_email("  pat@example.TEST ")).to contain_exactly(mine)
  end

  it "finds nothing for a blank email" do
    order("pat@example.test", "cs_1")
    expect(commerce::Order.for_email("")).to be_empty
  end
end
