# frozen_string_literal: true

require "support/commerce_db"
require "ostruct"
require "erb"
require File.expand_path("../../engines/parallex_cms-commerce/lib/parallex_cms/commerce/mail_setup", __dir__)
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/owner_notifier", __dir__)
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/order_from_checkout_session", __dir__)

RSpec.describe "Emails to the shop owner" do
  let(:commerce) { ParallexCms::Commerce }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  around do |example|
    saved = ENV.values_at("SHOP_OWNER_EMAIL", "SHOP_NAME")
    ENV.delete("SHOP_OWNER_EMAIL")
    ENV.delete("SHOP_NAME")
    example.run
  ensure
    %w[SHOP_OWNER_EMAIL SHOP_NAME].zip(saved) { |k, v| v ? ENV[k] = v : ENV.delete(k) }
  end

  describe ParallexCms::Commerce::ShopSetting do
    it "has no address until the owner or the shop's environment gives one" do
      expect(described_class.owner_email).to be_nil
    end

    it "uses SHOP_OWNER_EMAIL until the owner saves the setting" do
      ENV["SHOP_OWNER_EMAIL"] = "env@example.test"
      expect(described_class.owner_email).to eq("env@example.test")
    end

    it "uses what the owner saved, even over the environment" do
      ENV["SHOP_OWNER_EMAIL"] = "env@example.test"
      described_class.create!(owner_email: "owner@example.test")
      expect(described_class.owner_email).to eq("owner@example.test")
    end

    it "lets the owner change it" do
      described_class.create!(owner_email: "old@example.test")
      described_class.current.update!(owner_email: "new@example.test")
      expect(described_class.owner_email).to eq("new@example.test")
      expect(described_class.count).to eq(1)
    end

    it "treats a saved blank as 'send me nothing', even when the environment names an address" do
      ENV["SHOP_OWNER_EMAIL"] = "env@example.test"
      described_class.create!(owner_email: "owner@example.test")
      described_class.current.update!(owner_email: "   ")
      expect(described_class.owner_email).to be_nil
    end

    it "refuses an address that is not an email, and keeps the old one" do
      described_class.create!(owner_email: "ok@example.test")
      setting = described_class.current
      expect(setting.update(owner_email: "not an email")).to be(false)
      expect(described_class.owner_email).to eq("ok@example.test")
    end

    it "refuses an address that is far too long" do
      expect(described_class.new(owner_email: "#{'a' * 200}@example.test")).not_to be_valid
    end

    it "does not pick a person's address for any shop on its own" do
      expect(File.read(File.expand_path("../../engines/parallex_cms-commerce/app/models/parallex_cms/commerce/shop_setting.rb", __dir__)))
        .not_to include("sample")
    end

    it "has no shop name until the owner or the shop's environment gives one" do
      expect(described_class.shop_name).to be_nil
      ENV["SHOP_NAME"] = "Env Shop"
      expect(described_class.shop_name).to eq("Env Shop")
    end

    it "uses the shop name the owner saved, over the environment, and a saved blank means no name" do
      ENV["SHOP_NAME"] = "Env Shop"
      described_class.create!(shop_name: "Sample Prints")
      expect(described_class.shop_name).to eq("Sample Prints")
      described_class.current.update!(shop_name: "  ")
      expect(described_class.shop_name).to be_nil
    end

    it "keeps the shop name to one tidy line of at most 80 characters" do
      expect(described_class.create!(shop_name: "  Sample \r\n Prints ").shop_name).to eq("Sample Prints")
      expect(described_class.new(shop_name: "a" * 81)).not_to be_valid
    end

    it "saves the shop name and the email together without touching the other" do
      described_class.create!(owner_email: "owner@example.test")
      described_class.current.update!(shop_name: "Sample Wigs")
      expect([described_class.owner_email, described_class.shop_name]).to eq(["owner@example.test", "Sample Wigs"])
    end

    it "adds the shop name column to a shop that got the first version of the table" do
      conn = ActiveRecord::Base.connection
      conn.remove_column(:parallex_cms_commerce_shop_settings, :shop_name)
      source = ERB.new(File.read(File.join(templates, "add_shop_settings.rb.tt"))).result
      Object.class_eval(source) unless Object.const_defined?(:AddShopSettingsToParallexCmsCommerce)
      2.times { AddShopSettingsToParallexCmsCommerce.new.up }
      described_class.reset_column_information
      expect(conn.column_exists?(:parallex_cms_commerce_shop_settings, :shop_name)).to be(true)
    end

    it "is created by the upgrade migration the same way the install makes it, and the upgrade can run twice" do
      columns = ->(table) { ActiveRecord::Base.connection.columns(table).to_h { |c| [c.name, [c.type, c.null, c.default]] } }
      installed = columns.call(:parallex_cms_commerce_shop_settings)

      ActiveRecord::Base.connection.drop_table(:parallex_cms_commerce_shop_settings)
      source = ERB.new(File.read(File.join(templates, "add_shop_settings.rb.tt"))).result
      Object.class_eval(source) unless Object.const_defined?(:AddShopSettingsToParallexCmsCommerce)
      2.times { AddShopSettingsToParallexCmsCommerce.new.up }
      2.times { AddChoiceAndQuoteSettingsToParallexCmsCommerce.new.up }
      2.times { AddShopWordingToParallexCmsCommerce.new.up }
      2.times { AddShippingChoiceToParallexCmsCommerce.new.up }
      described_class.reset_column_information

      expect(columns.call(:parallex_cms_commerce_shop_settings)).to eq(installed)
    end
  end

  describe ParallexCms::Commerce::MailSetup do
    let(:mailer) do
      Class.new do
        attr_accessor :delivery_method, :raise_delivery_errors, :smtp_settings, :defaults

        def default(options)
          @defaults = options
        end
      end.new
    end

    it "does nothing when no mail service is named" do
      expect(described_class.apply(mailer, {})).to be(false)
      expect(mailer.delivery_method).to be_nil
      expect(described_class.configured?({})).to be(false)
    end

    it "sets up Postmark from the server token alone, as both user name and password" do
      env = { "POSTMARK_SERVER_TOKEN" => " tok-123 ", "MAIL_FROM" => "shop@example.test" }
      expect(described_class.apply(mailer, env)).to be(true)
      expect(mailer.delivery_method).to eq(:smtp)
      expect(mailer.smtp_settings).to include(address: "smtp.postmarkapp.com", port: 587, user_name: "tok-123",
                                              password: "tok-123", enable_starttls_auto: true)
      expect(mailer.defaults).to eq(from: "shop@example.test")
    end

    it "sets up any SMTP service from SMTP_* variables, with port 587 unless told otherwise" do
      env = { "SMTP_ADDRESS" => "mail.example.test", "SMTP_USERNAME" => "me@example.test", "SMTP_PASSWORD" => "pw" }
      described_class.apply(mailer, env)
      expect(mailer.smtp_settings).to include(address: "mail.example.test", port: 587, user_name: "me@example.test", password: "pw")
      expect(mailer.defaults).to eq(from: "me@example.test")
      described_class.apply(mailer, env.merge("SMTP_PORT" => "2525"))
      expect(mailer.smtp_settings[:port]).to eq(2525)
    end

    it "prefers SMTP_ADDRESS when both are set" do
      described_class.apply(mailer, { "SMTP_ADDRESS" => "mail.example.test", "POSTMARK_SERVER_TOKEN" => "tok" })
      expect(mailer.smtp_settings[:address]).to eq("mail.example.test")
    end

    it "gives up waiting on a dead mail server quickly" do
      described_class.apply(mailer, { "POSTMARK_SERVER_TOKEN" => "tok" })
      expect(mailer.smtp_settings).to include(open_timeout: 5, read_timeout: 10)
    end

    it "does not guess a sender for Postmark, since a token is not an address" do
      described_class.apply(mailer, { "POSTMARK_SERVER_TOKEN" => "tok" })
      expect(mailer.defaults).to be_nil
      expect(described_class.from_address({ "POSTMARK_SERVER_TOKEN" => "tok" })).to be_nil
    end
  end

  describe ParallexCms::Commerce::OwnerNotifier do
    let(:delivery) { Struct.new(:log) { def deliver_now; log << :sent; end }.new([]) }

    before do
      stub_const("ParallexCms::Commerce::OwnerMailer", Class.new do
        class << self
          attr_accessor :calls, :delivery, :fail_with
          def new_quote_request(record, to) = build(:new_quote_request, record, to)
          def new_order(record, to) = build(:new_order, record, to)

          def build(kind, record, to)
            (self.calls ||= []) << [kind, record, to]
            raise fail_with if fail_with

            delivery
          end
        end
      end)
      commerce::OwnerMailer.delivery = delivery
    end

    it "emails the saved address" do
      commerce::ShopSetting.create!(owner_email: "owner@example.test")
      expect(described_class.notify(:new_order, :an_order)).to be(true)
      expect(commerce::OwnerMailer.calls).to eq([[:new_order, :an_order, "owner@example.test"]])
      expect(delivery.log).to eq([:sent])
    end

    it "sends nothing when the shop has no address" do
      expect(described_class.notify(:new_order, :an_order)).to be(false)
      expect(commerce::OwnerMailer.calls).to be_nil
    end

    it "follows the owner when the address changes" do
      commerce::ShopSetting.create!(owner_email: "one@example.test")
      commerce::ShopSetting.current.update!(owner_email: "two@example.test")
      described_class.notify(:new_quote_request, :a_request)
      expect(commerce::OwnerMailer.calls.last.last).to eq("two@example.test")
    end

    it "never raises when the mail server fails" do
      commerce::ShopSetting.create!(owner_email: "owner@example.test")
      commerce::OwnerMailer.fail_with = Net::OpenTimeout.new("mail server did not answer")
      expect(described_class.notify(:new_order, :an_order)).to be(false)
    end

    it "refuses a kind it does not know" do
      expect { described_class.notify(:something_else, :x) }.to raise_error(ArgumentError)
    end
  end

  describe "a paid order" do
    let(:product) { commerce::Product.create!(name: "Coaster", price_dollars: "12") }
    let(:variant) { product.variants.create!(options: { "Color" => "Blue" }, stock_quantity: 5) }
    let(:cart) { commerce::Cart.create! }

    before do
      cart.cart_items.create!(variant: variant, quantity: 1)
      commerce::ShopSetting.create!(owner_email: "owner@example.test")
    end

    def stripe_session(id: "cs_mail_1")
      OpenStruct.new(id: id, metadata: { "cart_id" => cart.id.to_s }, amount_total: 1_200,
                     customer_details: OpenStruct.new(email: "buyer@example.test", name: "Buyer"), customer_email: nil)
    end

    it "tells the owner once, after the order exists, and not again when Stripe repeats the webhook" do
      allow(commerce::OwnerNotifier).to receive(:notify) do |kind, order|
        expect(kind).to eq(:new_order)
        expect(order).to be_persisted
        expect(order.order_items.count).to eq(1)
      end
      2.times { commerce::OrderFromCheckoutSession.new(stripe_session).call }
      expect(commerce::OwnerNotifier).to have_received(:notify).once
    end

    it "is still saved when telling the owner blows up in any way at all" do
      allow(commerce::OwnerNotifier).to receive(:notify).and_raise(RuntimeError, "mail exploded")
      expect { commerce::OrderFromCheckoutSession.new(stripe_session).call }.not_to raise_error
      expect(commerce::Order.find_by(stripe_checkout_session_id: "cs_mail_1")).to be_present
      expect(variant.reload.stock_quantity).to eq(4)
    end
  end
end
