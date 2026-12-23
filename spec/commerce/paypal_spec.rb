# frozen_string_literal: true

require "support/commerce_db"
require "erb"
engine_services = File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce", __dir__)
require File.join(engine_services, "paypal_checkout")
require File.join(engine_services, "order_from_paypal")

RSpec.describe "paying with PayPal" do
  let(:commerce) { ParallexCms::Commerce }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }
  let(:stocked) { commerce::Product.create!(name: "Stock wig", price_dollars: "100") }
  let(:on_demand) { commerce::Product.create!(name: "Ordered wig", price_dollars: "200", made_to_order: true, supplier: "Acme Hair") }
  let(:stock_variant) { stocked.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
  let(:demand_variant) { on_demand.variants.create!(options: { "Color" => "Brown" }) }
  let(:cart) { commerce::Cart.create!(email: "pat@example.test") }
  let(:paypal) { instance_double(commerce::PaypalClient) }

  before { allow(commerce::PaypalClient).to receive(:new).and_return(paypal) }

  def money = commerce::PaypalClient.money(commerce::PaypalCheckout.amount_cents(cart))

  def approved(intent: "CAPTURE", value: nil, shipping: nil, status: "APPROVED")
    unit = { "custom_id" => cart.id.to_s, "amount" => { "currency_code" => "USD", "value" => value || money } }
    unit["shipping"] = shipping if shipping
    { "id" => "PPORDER1", "status" => status, "intent" => intent,
      "payer" => { "email_address" => "payer@example.test", "name" => { "given_name" => "Pat", "surname" => "Buyer" } },
      "purchase_units" => [unit] }
  end

  def with_payments(order, payments)
    order.merge("status" => "COMPLETED", "purchase_units" => [order["purchase_units"].first.merge("payments" => payments)])
  end

  def captured(order, status: "COMPLETED") = with_payments(order, "captures" => [{ "id" => "CAP1", "status" => status }])
  def authorized(order) = with_payments(order, "authorizations" => [{ "id" => "AUTH1", "status" => "CREATED" }])

  describe "the client's plain helpers" do
    it "writes cents as PayPal wants them and reads them back" do
      expect(commerce::PaypalClient.money(1250)).to eq("12.50")
      expect(commerce::PaypalClient.money(5)).to eq("0.05")
      expect(commerce::PaypalClient.cents("12.50")).to eq(1250)
    end

    it "is set up only when both keys are there, and live only when told" do
      expect(commerce::PaypalClient.configured?({})).to be(false)
      expect(commerce::PaypalClient.configured?({ "PAYPAL_CLIENT_ID" => "a", "PAYPAL_CLIENT_SECRET" => "b" })).to be(true)
      expect(commerce::PaypalClient.live?({ "PAYPAL_MODE" => "Live" })).to be(true)
      expect(commerce::PaypalClient.live?({})).to be(false)
    end

    it "refuses an id that could change the web address" do
      allow(commerce::PaypalClient).to receive(:new).and_call_original
      client = commerce::PaypalClient.new(env: { "PAYPAL_CLIENT_ID" => "a", "PAYPAL_CLIENT_SECRET" => "b" })
      expect { client.get_order("../../v1/x") }.to raise_error(commerce::PaypalClient::Error, /not a PayPal id/)
    end
  end

  describe "talking to PayPal" do
    let(:env) { { "PAYPAL_CLIENT_ID" => "id-#{SecureRandom.hex(4)}", "PAYPAL_CLIENT_SECRET" => "secret" } }
    let(:client) { commerce::PaypalClient.new(env: env) }
    let(:sent) { [] }

    # The outer setup swaps in a stand-in; this group tests the real client.
    before { allow(commerce::PaypalClient).to receive(:new).and_call_original }

    def reply(code, body) = instance_double(Net::HTTPResponse, code: code.to_s, body: body.is_a?(String) ? body : JSON.generate(body))

    # Answers the sign-in token first, then whatever `answers` holds, and remembers what was sent.
    def stub_network(*answers)
      queue = [reply(200, { "access_token" => "tok123", "expires_in" => 32_000 }), *answers]
      allow(client).to receive(:send_request) do |uri, message|
        sent << [uri, message]
        queue.shift
      end
    end

    it "signs in once, then sends the token and a request id with each call" do
      stub_network(reply(201, { "id" => "A" }), reply(200, { "id" => "B" }))
      client.create_order({ intent: "CAPTURE" }, request_id: "req-1")
      client.get_order("PPORDER1")

      expect(sent.map { |uri, _| uri.to_s }).to eq(
        ["https://api-m.sandbox.paypal.com/v1/oauth2/token", "https://api-m.sandbox.paypal.com/v2/checkout/orders",
         "https://api-m.sandbox.paypal.com/v2/checkout/orders/PPORDER1"]
      )
      _, create = sent[1]
      expect(create["Authorization"]).to eq("Bearer tok123")
      expect(create["PayPal-Request-Id"]).to eq("req-1")
      expect(JSON.parse(create.body)).to eq({ "intent" => "CAPTURE" })
      _, token_request = sent[0]
      expect(token_request["Authorization"]).to start_with("Basic ")
      expect(token_request.body).to eq("grant_type=client_credentials")
    end

    it "goes to PayPal's live address only when told it is live" do
      live = commerce::PaypalClient.new(env: env.merge("PAYPAL_MODE" => "live"))
      allow(live).to receive(:send_request) { |uri, _| sent << [uri, nil]; reply(200, { "access_token" => "t", "expires_in" => 9000, "id" => "X" }) }
      live.get_order("PPORDER1")
      expect(sent.map { |uri, _| uri.host }.uniq).to eq(["api-m.paypal.com"])
    end

    it "turns PayPal's refusal into a plain sentence" do
      stub_network(reply(422, { "name" => "UNPROCESSABLE_ENTITY", "message" => "The requested action could not be performed.",
                                "details" => [{ "issue" => "AUTHORIZATION_EXPIRED", "description" => "The authorization has expired." }] }))
      expect { client.void_authorization("AUTH1") }.to raise_error(
        commerce::PaypalClient::Error, "The requested action could not be performed. The authorization has expired."
      )
    end

    it "says so when PayPal's answer is not readable" do
      stub_network(reply(502, "<html>Bad gateway</html>"))
      expect { client.get_order("PPORDER1") }.to raise_error(commerce::PaypalClient::Error, /could not be read \(status 502\)/)
    end

    it "says so when the keys are wrong" do
      allow(client).to receive(:send_request).and_return(reply(401, { "error" => "invalid_client", "error_description" => "Client Authentication failed" }))
      expect { client.get_order("PPORDER1") }.to raise_error(commerce::PaypalClient::Error, /Client Authentication failed/)
    end

    it "sends the amount as dollars and cents and frees the rest of a hold" do
      stub_network(reply(201, { "id" => "CAP1", "status" => "COMPLETED" }))
      client.capture_authorization("AUTH1", 20_000)
      _, message = sent.last
      expect(JSON.parse(message.body)).to eq({ "amount" => { "currency_code" => "USD", "value" => "200.00" }, "final_capture" => true })
      expect(message["PayPal-Request-Id"]).to eq("capture-AUTH1-20000")
    end

    it "asks PayPal whether a notification is genuine" do
      stub_network(reply(200, { "verification_status" => "SUCCESS" }), reply(200, { "verification_status" => "FAILURE" }))
      headers = { "PAYPAL-AUTH-ALGO" => "SHA256withRSA", "PAYPAL-CERT-URL" => "https://x", "PAYPAL-TRANSMISSION-ID" => "1",
                  "PAYPAL-TRANSMISSION-SIG" => "sig", "PAYPAL-TRANSMISSION-TIME" => "now" }
      body = JSON.generate({ "event_type" => "PAYMENT.AUTHORIZATION.VOIDED" })
      expect(client.verify_webhook(headers: headers, body: body, webhook_id: "WH1")).to be(true)
      expect(client.verify_webhook(headers: headers, body: body, webhook_id: "WH1")).to be(false)
      expect(client.verify_webhook(headers: headers, body: "not json", webhook_id: "WH1")).to be(false)
      expect(JSON.parse(sent[1][1].body)).to include("webhook_id" => "WH1", "transmission_sig" => "sig")
    end
  end

  describe "starting the payment" do
    def start
      commerce::PaypalCheckout.new(cart, return_url: "https://x.test/back", cancel_url: "https://x.test/cart").create
    end

    before do
      allow(paypal).to receive(:create_order).and_return(
        { "id" => "PPORDER1", "links" => [{ "rel" => "self", "href" => "https://api/x" }, { "rel" => "payer-action", "href" => "https://paypal.test/approve" }] }
      )
    end

    it "takes the money at once for stocked items, and sends the buyer to PayPal" do
      cart.cart_items.create!(variant: stock_variant, quantity: 2)
      result = start
      expect(result.approve_url).to eq("https://paypal.test/approve")
      expect(result.paypal_order_id).to eq("PPORDER1")
      expect(paypal).to have_received(:create_order) do |body|
        expect(body[:intent]).to eq("CAPTURE")
        unit = body[:purchase_units].first
        expect(unit[:amount]).to eq({ currency_code: "USD", value: "200.00" })
        expect(unit[:custom_id]).to eq(cart.id.to_s)
        expect(body[:payment_source][:paypal][:experience_context][:return_url]).to eq("https://x.test/back")
      end
    end

    it "only holds the money when something is ordered from a supplier" do
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      start
      expect(paypal).to have_received(:create_order).with(hash_including(intent: "AUTHORIZE"))
    end

    it "says so when PayPal gives nowhere to send the buyer" do
      allow(paypal).to receive(:create_order).and_return({ "id" => "PPORDER1", "links" => [] })
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      expect { start }.to raise_error(commerce::PaypalClient::Error, /where to send/)
    end

    it "does not start a payment for nothing" do
      expect { start }.to raise_error(commerce::PaypalClient::Error, /nothing to pay/)
    end
  end

  describe "the buyer coming back" do
    def come_back = commerce::OrderFromPaypal.new("PPORDER1").call

    before { cart.cart_items.create!(variant: stock_variant, quantity: 1) }

    it "takes the payment and makes a paid order like a card order" do
      allow(paypal).to receive(:get_order).and_return(approved)
      allow(paypal).to receive(:capture_order) { captured(approved) }

      outcome = come_back
      order = outcome.order
      expect(outcome.error).to be_nil
      expect(order).to be_paid
      expect(order.payment_provider).to eq("paypal")
      expect(order.paypal?).to be(true)
      expect(order.payment_label).to eq("PayPal")
      expect(order.paypal_order_id).to eq("PPORDER1")
      expect(order.paypal_capture_id).to eq("CAP1")
      expect(order.stripe_checkout_session_id).to eq("paypal-PPORDER1")
      expect(order.total_cents).to eq(10_000)
      expect(order.customer_email).to eq("pat@example.test")
      expect(order.customer_name).to eq("Pat Buyer")
      expect(order.order_items.count).to eq(1)
      expect(stock_variant.reload.stock_quantity).to eq(4)
      expect(cart.reload.status).to eq("converted")
    end

    it "is safe to run twice: one order, one charge" do
      allow(paypal).to receive(:get_order).and_return(approved)
      allow(paypal).to receive(:capture_order) { captured(approved) }
      first = come_back.order
      second = come_back.order
      expect(second).to eq(first)
      expect(commerce::Order.count).to eq(1)
      expect(paypal).to have_received(:capture_order).once
    end

    it "builds the order when PayPal already took the money on an earlier visit" do
      allow(paypal).to receive(:get_order).and_return(captured(approved))
      allow(paypal).to receive(:capture_order)
      expect(come_back.order).to be_paid
      expect(paypal).not_to have_received(:capture_order)
    end

    it "uses the address PayPal collected when the cart has none" do
      shipping = { "name" => { "full_name" => "Pat Buyer" },
                   "address" => { "address_line_1" => "1 Main St", "admin_area_2" => "Reston", "admin_area_1" => "VA",
                                  "postal_code" => "20190", "country_code" => "US" } }
      allow(paypal).to receive(:get_order).and_return(approved(shipping: shipping))
      allow(paypal).to receive(:capture_order) { captured(approved(shipping: shipping)) }
      order = come_back.order
      expect(order.shipping_line1).to eq("1 Main St")
      expect(order.shipping_city).to eq("Reston")
      expect(order.shipping_postal_code).to eq("20190")
    end

    it "refuses, and charges nothing, when the cart changed while the buyer was at PayPal" do
      allow(paypal).to receive(:get_order).and_return(approved(value: "1.00"))
      allow(paypal).to receive(:capture_order)
      outcome = come_back
      expect(outcome.order).to be_nil
      expect(outcome.error).to match(/cart changed/)
      expect(paypal).not_to have_received(:capture_order)
      expect(commerce::Order.count).to eq(0)
    end

    it "refuses a payment the buyer never approved" do
      allow(paypal).to receive(:get_order).and_return(approved(status: "CREATED"))
      allow(paypal).to receive(:capture_order)
      expect(come_back.error).to match(/did not approve/)
      expect(paypal).not_to have_received(:capture_order)
    end

    it "refuses when PayPal declines the money" do
      allow(paypal).to receive(:get_order).and_return(approved)
      allow(paypal).to receive(:capture_order) { captured(approved, status: "DECLINED") }
      outcome = come_back
      expect(outcome.order).to be_nil
      expect(outcome.error).to match(/declined/)
      expect(commerce::Order.count).to eq(0)
      expect(cart.reload.status).not_to eq("converted")
    end

    it "says plainly when PayPal cannot be reached" do
      allow(paypal).to receive(:get_order).and_raise(commerce::PaypalClient::Error, "PayPal could not be reached (SocketError).")
      outcome = come_back
      expect(outcome.order).to be_nil
      expect(outcome.error).to match(/could not be reached/)
    end

    it "waits for payment when PayPal has not cleared the money yet" do
      allow(paypal).to receive(:get_order).and_return(approved)
      allow(paypal).to receive(:capture_order) { captured(approved, status: "PENDING") }
      order = come_back.order
      expect(order).to be_pending
      expect(order.paid_at).to be_nil
    end

    it "does nothing for a payment that is not in the shop" do
      allow(paypal).to receive(:get_order).and_return(approved.merge("purchase_units" => [{ "custom_id" => "999999" }]))
      expect(come_back.error).to match(/could not find your cart/)
    end

    it "holds the money, not takes it, when something is ordered from a supplier" do
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      allow(paypal).to receive(:get_order).and_return(approved(intent: "AUTHORIZE"))
      allow(paypal).to receive(:authorize_order) { authorized(approved(intent: "AUTHORIZE")) }
      order = come_back.order
      expect(order).to be_held
      expect(order.paypal_authorization_id).to eq("AUTH1")
      expect(order.paypal_capture_id).to be_nil
      expect(order.paid_at).to be_nil
      expect(order.hold_expires_at.to_date).to eq((order.created_at + 29.days).to_date)
    end
  end

  describe "an order that was paid with PayPal" do
    def held_order
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      allow(paypal).to receive(:get_order).and_return(approved(intent: "AUTHORIZE"))
      allow(paypal).to receive(:authorize_order) { authorized(approved(intent: "AUTHORIZE")) }
      commerce::OrderFromPaypal.new("PPORDER1").call.order
    end

    it "charges the held money when the owner confirms, less lines the supplier could not supply" do
      order = held_order
      allow(paypal).to receive(:capture_authorization).and_return({ "id" => "CAP9", "status" => "COMPLETED" })
      expect(order.confirm_and_charge).to be_truthy
      expect(paypal).to have_received(:capture_authorization).with("AUTH1", 20_000)
      order.reload
      expect(order).to be_paid
      expect(order.captured_cents).to eq(20_000)
      expect(order.paypal_capture_id).to eq("CAP9")
      expect(order.paid_at).not_to be_nil
    end

    it "stays on hold, with a plain reason, when PayPal will not take the money" do
      order = held_order
      allow(paypal).to receive(:capture_authorization).and_raise(commerce::PaypalClient::Error, "The authorization has expired.")
      expect(order.confirm_and_charge).to be(false)
      expect(order.errors.full_messages.join).to match(/PayPal could not charge this payment: The authorization has expired/)
      expect(order.reload).to be_held
    end

    it "does not call a charge done unless PayPal says completed" do
      order = held_order
      allow(paypal).to receive(:capture_authorization).and_return({ "id" => "CAP9", "status" => "DECLINED" })
      expect(order.confirm_and_charge).to be(false)
      expect(order.reload).to be_held
    end

    it "lets the hold go (voids it) when the owner cancels" do
      order = held_order
      allow(paypal).to receive(:void_authorization).and_return({})
      expect(order.cancel).to be_truthy
      expect(paypal).to have_received(:void_authorization).with("AUTH1")
      expect(order.reload).to be_cancelled
    end

    it "stays on hold when PayPal will not void it" do
      order = held_order
      allow(paypal).to receive(:void_authorization).and_raise(commerce::PaypalClient::Error, "Not allowed.")
      expect(order.cancel).to be(false)
      expect(order.reload).to be_held
    end

    it "shows as cancelled when PayPal says the hold lapsed" do
      order = held_order
      commerce::Order.hold_released_by_paypal("AUTH1")
      expect(order.reload).to be_cancelled
      expect(commerce::Order.hold_released_by_paypal(nil)).to be_nil
    end

    it "tells the owner, in the new-order email, that the PayPal money is held" do
      order = held_order
      path = File.expand_path("../../engines/parallex_cms-commerce/app/views/parallex_cms/commerce/owner_mailer/new_order.text.erb", __dir__)
      scope = Object.new
      scope.instance_variable_set(:@order, order)
      text = ERB.new(File.read(path)).result(scope.instance_eval { binding })
      expect(text).to include("The customer's PayPal payment is on hold, not charged yet.")
    end

    it "names PayPal, and Stripe for the others" do
      expect(held_order.payment_service).to eq("PayPal")
      stripe_order = commerce::Order.create!(stripe_checkout_session_id: "cs_1", customer_email: "a@b.test", total_cents: 100, status: :paid)
      expect(stripe_order.payment_service).to eq("Stripe")
      expect(stripe_order.paypal?).to be(false)
      expect(stripe_order.hold_expires_at.to_date).to eq((stripe_order.created_at + 7.days).to_date)
    end
  end

  describe "refunding a PayPal order" do
    let(:order) do
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      allow(paypal).to receive(:get_order).and_return(approved)
      allow(paypal).to receive(:capture_order) { captured(approved) }
      commerce::OrderFromPaypal.new("PPORDER1").call.order
    end

    it "refunds the capture and records PayPal's id" do
      allow(paypal).to receive(:refund_capture).and_return({ "id" => "REF1", "status" => "COMPLETED" })
      refund = commerce::Refunder.new(order, amount_cents: 2_500, reason: "Damaged").call
      expect(paypal).to have_received(:refund_capture).with("CAP1", 2_500)
      expect(refund.paypal_refund_id).to eq("REF1")
      expect(refund.stripe_refund_id).to be_nil
      expect(order.reload.refunded_cents).to eq(2_500)
    end

    it "marks the order refunded once all of it is given back" do
      allow(paypal).to receive(:refund_capture).and_return({ "id" => "REF1", "status" => "COMPLETED" })
      commerce::Refunder.new(order, amount_cents: 10_000).call
      expect(order.reload).to be_refunded
    end

    it "records nothing when PayPal refuses" do
      allow(paypal).to receive(:refund_capture).and_raise(commerce::PaypalClient::Error, "Refund not allowed.")
      refunder = commerce::Refunder.new(order, amount_cents: 2_500)
      expect(refunder.call).to be_nil
      expect(refunder.error).to match(/PayPal could not refund this payment: Refund not allowed. Nothing was changed./)
      expect(order.reload.refunded_cents).to eq(0)
      expect(order.refunds.count).to eq(0)
    end

    it "records nothing when PayPal answers with a refund it did not make" do
      allow(paypal).to receive(:refund_capture).and_return({ "id" => "REF1", "status" => "FAILED" })
      refunder = commerce::Refunder.new(order, amount_cents: 2_500)
      expect(refunder.call).to be_nil
      expect(refunder.error).to match(/did not accept/)
      expect(order.refunds.count).to eq(0)
    end
  end

  describe "the upgrade" do
    it "is safe to run twice and leaves the order columns in place" do
      Object.class_eval(ERB.new(File.read(File.join(templates, "add_paypal.rb.tt"))).result)
      expect { AddPaypalToParallexCmsCommerce.new.up }.not_to raise_error
      orders = commerce::Order.column_names
      expect(orders).to include("payment_provider", "paypal_order_id", "paypal_authorization_id", "paypal_capture_id")
      expect(commerce::Refund.column_names).to include("paypal_refund_id")
    end
  end
end
