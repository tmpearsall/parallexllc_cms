# frozen_string_literal: true

require "support/commerce_db"
require "erb"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/order_lines", __dir__)

RSpec.describe "Return rules" do
  let(:commerce) { ParallexCms::Commerce }
  let(:rule_class) { commerce::ReturnRule }

  # The two Parallex Prints rules, as the owner gave them.
  let(:custom) do
    rule_class.create!(name: "Custom items", returns_accepted: false, defect_days: 7, remedy: "replacement",
                       replacement_shipping_paid_by: "shop")
  end
  let(:off_the_shelf) do
    rule_class.create!(name: "Off the shelf", returns_accepted: true, return_days: 30, condition_text: "in unused condition",
                       return_shipping_paid_by: "buyer")
  end

  describe "the sentence buyers read" do
    it "says final sale and covers a defect, for custom items" do
      expect(custom.summary).to eq(
        "Final sale. No returns. If an item arrives defective, tell us within 7 days of delivery and we will replace it. " \
        "We pay the shipping on the replacement."
      )
    end

    it "says the days, the condition and who pays, for off the shelf items" do
      expect(off_the_shelf.summary).to eq("Returns accepted within 30 days of delivery, in unused condition. You pay the return shipping.")
    end

    it "fits a shop that is not a print shop: a plain final sale with nothing said about defects" do
      expect(rule_class.new(name: "Final sale").summary).to eq("Final sale. No returns.")
    end

    it "handles one day, a refund, and the shop paying return shipping" do
      rule = rule_class.new(name: "Generous", returns_accepted: true, return_days: 1, return_shipping_paid_by: "shop",
                            defect_days: 1, remedy: "refund")
      expect(rule.summary).to eq(
        "Returns accepted within 1 day of delivery. We pay the return shipping. " \
        "If an item arrives defective, tell us within 1 day of delivery and we will refund it."
      )
    end

    it "says the buyer pays for a replacement when the rule says so" do
      rule = rule_class.new(name: "x", defect_days: 5, remedy: "either", replacement_shipping_paid_by: "buyer")
      expect(rule.summary).to include("replace or refund it", "You pay the shipping on the replacement.")
    end

    it "uses the owner's own words when given" do
      rule = rule_class.new(name: "x", short_text: "All sales final.", long_text: "Every piece is made for you.\n\nWe cannot resell it.")
      expect(rule.summary).to eq("All sales final.")
      expect(rule.policy_text).to eq("Every piece is made for you.\n\nWe cannot resell it.")
    end

    it "uses the written sentence for the policy page when there is no long text" do
      expect(custom.policy_text).to eq(custom.summary)
    end
  end

  describe "checks" do
    it "needs days when returns are accepted" do
      rule = rule_class.new(name: "x", returns_accepted: true)
      expect(rule).not_to be_valid
      expect(rule.errors.full_messages.join).to match(/Return days is needed when returns are accepted/)
    end

    it "needs a name, and no two rules share one" do
      expect(rule_class.new).not_to be_valid
      custom
      expect(rule_class.new(name: "custom ITEMS")).not_to be_valid
    end

    it "refuses days that are zero, negative or not whole" do
      %w[0 -3 2.5].each { |days| expect(rule_class.new(name: "x#{days}", defect_days: days)).not_to be_valid }
    end

    it "refuses an unknown remedy or payer" do
      expect(rule_class.new(name: "a", remedy: "gift")).not_to be_valid
      expect(rule_class.new(name: "b", return_shipping_paid_by: "moon")).not_to be_valid
    end
  end

  describe "the shop's default" do
    it "is nil when the shop has no rules, so nothing is said" do
      expect(rule_class.default_rule).to be_nil
    end

    it "is the one marked, and marking another moves it" do
      first = rule_class.create!(name: "One", is_default: true)
      second = rule_class.create!(name: "Two")
      expect(rule_class.default_rule).to eq(first)
      second.update!(is_default: true)
      expect(rule_class.default_rule).to eq(second)
      expect(first.reload.is_default).to be(false)
    end

    it "is the first rule when none is marked" do
      first = rule_class.create!(name: "One", position: 1)
      rule_class.create!(name: "Two", position: 2)
      expect(rule_class.default_rule).to eq(first)
    end
  end

  describe "on a product" do
    let(:coaster) { commerce::Product.create!(name: "Coaster set", price_dollars: "12") }

    it "uses the rule picked on it" do
      custom.update!(is_default: true)
      coaster.update!(return_rule: off_the_shelf)
      expect(coaster.return_summary).to eq(off_the_shelf.summary)
    end

    it "falls back to the shop's default" do
      custom.update!(is_default: true)
      expect(coaster.return_summary).to eq(custom.summary)
    end

    it "says nothing when the shop has no rules" do
      expect(coaster.return_summary).to be_nil
    end

    it "falls back to the default when a rule is removed, and keeps the product" do
      custom.update!(is_default: true)
      coaster.update!(return_rule: off_the_shelf)
      off_the_shelf.destroy
      expect(coaster.reload.return_rule_id).to be_nil
      expect(coaster.return_summary).to eq(custom.summary)
    end
  end

  describe "on an order" do
    let(:coaster) { commerce::Product.create!(name: "Coaster set", price_dollars: "12", return_rule: off_the_shelf) }
    let(:variant) { coaster.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
    let(:cart) { commerce::Cart.create!(email: "pat@example.test") }

    it "keeps the wording the buyer was shown, even if the rule changes later" do
      item = cart.cart_items.create!(variant: variant, quantity: 1)
      order = commerce::Order.create!(stripe_checkout_session_id: "cs_rr", customer_email: "pat@example.test", total_cents: 1200, status: :paid)
      line = order.order_items.create!(commerce::OrderLines.attributes_for(item))
      expect(line.return_summary).to eq("Returns accepted within 30 days of delivery, in unused condition. You pay the return shipping.")
      off_the_shelf.update!(return_days: 60)
      expect(line.reload.return_summary).to include("30 days")
      expect(coaster.reload.return_summary).to include("60 days")
    end
  end

  describe "the upgrade" do
    it "is safe to run twice" do
      templates = File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__)
      Object.class_eval(ERB.new(File.read(File.join(templates, "add_return_rules.rb.tt"))).result)
      expect { 2.times { AddReturnRulesToParallexCmsCommerce.new.up } }.not_to raise_error
    end

    it "is listed in the install and the upgrade" do
      generators = File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce", __dir__)
      expect(File.read(File.join(generators, "install_generator.rb"))).to include("add_return_rules.rb.tt")
      expect(File.read(File.join(generators, "upgrade_generator.rb"))).to include('"add_return_rules"')
    end
  end

  describe "two very different shops" do
    it "a wig shop needs one rule and a print shop needs two, with the same screens" do
      wig = rule_class.create!(name: "Final sale", is_default: true, short_text: "All sales are final, including custom orders.")
      expect(rule_class.count).to eq(1)
      expect(wig.summary).to eq("All sales are final, including custom orders.")
      custom
      off_the_shelf
      expect(rule_class.count).to eq(3)
    end
  end
end
