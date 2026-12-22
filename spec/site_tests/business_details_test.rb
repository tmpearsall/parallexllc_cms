# Click-through test for business details (pages engine). Runs inside a freshly built site, not under rspec:
#   parallex_cms new localcheck --domain localcheck.example --host docker --admin-email owner@example.test --with auth pages commerce booking
#   cp this file to localcheck/test/integration/business_details_test.rb, then in localcheck: bin/rails test
# Last run 2026-12-22: 3 tests, 37 assertions, all passing. (On a site upgraded from an older layout, the search-data
# assertions fail by design: the old layout keeps plain organization data.)

require "test_helper"

class BusinessDetailsTest < ActionDispatch::IntegrationTest
  def sign_in_owner
    ParallexCms::Auth::User.create!(email_address: "boss@example.test", password: "a-long-password-1", role: "owner")
    post "/admin/session", params: { email_address: "boss@example.test", password: "a-long-password-1" }
  end

  test "before any details the site shows plain organization data and no business block" do
    get "/"
    assert_response :success
    assert_match '"@type":"Organization"', response.body
    assert_no_match "business-phone", response.body
    assert_no_match "business-details", response.body
  end

  test "the owner saves details and every page shows them" do
    get "/manage/business"
    assert_response :redirect # behind the login

    sign_in_owner
    get "/manage/business"
    assert_response :success
    assert_select "input[name='setting[phone]']"
    assert_select "input[type=time]", 14

    patch "/manage/business", params: { setting: {
      business_name: "Your Wig Shop", business_type: "Store", phone: "(703) 555-0100", street: "1 King St", city: "Leesburg",
      region: "VA", postal_code: "20176", area_served: "Leesburg and Loudoun County", hours_note: "Fittings by appointment.",
      hours_tue_opens: "10:00", hours_tue_closes: "17:30"
    } }
    assert_redirected_to "/manage/business"

    get "/"
    assert_response :success
    assert_select "p.business-phone a[href='tel:7035550100']", text: "(703) 555-0100"
    assert_select "footer.business-details" do
      assert_select "address", text: /1 King St.*Leesburg, VA 20176/m
      assert_select "li", text: "Tuesday: 10 AM to 5:30 PM"
      assert_select "li", text: "Sunday: Closed"
    end
    assert_match '"@type":"Store"', response.body
    assert_match '"streetAddress":"1 King St"', response.body
    assert_no_match '"@type":"Organization"', response.body

    get "/booking"
    assert_select "footer.business-details"
  end

  test "a day with only one time is refused with a plain message" do
    sign_in_owner
    patch "/manage/business", params: { setting: { business_name: "X", phone: "703-555-0100", hours_mon_opens: "10:00" } }
    assert_response :unprocessable_entity
    assert_match "Monday", response.body
  end
end
