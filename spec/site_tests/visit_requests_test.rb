# Click-through test for visit requests. It runs inside a freshly built site, not under rspec:
#   parallex_cms new visitcheck --domain visitcheck.example --host docker --admin-email owner@example.test --with auth pages commerce booking
#   cp this file to visitcheck/test/integration/visit_requests_test.rb, then in visitcheck: bin/rails test
# Last run 2026-12-22: 7 tests, 60 assertions, all passing.

require "test_helper"

class VisitRequestsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["SHOP_OWNER_EMAIL"] = "owner@example.test"
    ActionMailer::Base.deliveries.clear
    @params = { visit_request: { name: "Ruth Hall", phone: "703-555-0142", best_times: "Weekday mornings",
                                 notes: "My private chemo note" } }
  end

  teardown { ENV.delete("SHOP_OWNER_EMAIL") }

  test "the booking page asks for a call, not a time slot" do
    get "/booking"
    assert_response :success
    assert_select "h1", "Request a visit"
    assert_select "input[name='visit_request[phone]']"
    assert_select "form[action='/booking/visit'][method='post']"
  end

  test "a request is saved and the owner is emailed without the private note" do
    assert_difference -> { ParallexCms::Booking::VisitRequest.count }, 1 do
      post "/booking/visit", params: @params
    end
    assert_redirected_to "/booking/visit/thanks"
    follow_redirect!
    assert_response :success
    assert_match "703-555-0142", response.body

    mail = ActionMailer::Base.deliveries.last
    assert_equal ["owner@example.test"], mail.to
    assert_match "Visit request from Ruth Hall", mail.subject
    assert_match "703-555-0142", mail.body.to_s
    assert_match %r{/booking/admin/visit_requests/\d+}, mail.body.to_s
    assert_no_match(/chemo/, mail.body.to_s)
    assert_match "left a note", mail.body.to_s
  end

  test "a request with no phone or email is refused" do
    assert_no_difference -> { ParallexCms::Booking::VisitRequest.count } do
      post "/booking/visit", params: { visit_request: { name: "Ruth" } }
    end
    assert_response :unprocessable_entity
    assert_match "phone number or an email", response.body
  end

  test "the hidden box catches scripts without saving anything" do
    assert_no_difference -> { ParallexCms::Booking::VisitRequest.count } do
      post "/booking/visit", params: @params.merge(website: "http://spam.example")
    end
    assert_redirected_to "/booking/visit/thanks"
    assert_empty ActionMailer::Base.deliveries
  end

  test "the owner's list is behind the login" do
    get "/booking/admin/visit_requests"
    assert_response :redirect
    assert_no_match "Ruth", response.body
  end

  test "an admin sees the request and its note, and can update it; an editor cannot" do
    post "/booking/visit", params: @params
    request = ParallexCms::Booking::VisitRequest.last

    ParallexCms::Auth::User.create!(email_address: "ed@example.test", password: "a-long-password-1", role: "editor")
    post "/admin/session", params: { email_address: "ed@example.test", password: "a-long-password-1" }
    get "/booking/admin/visit_requests"
    assert_response :forbidden
    delete "/admin/session"

    ParallexCms::Auth::User.create!(email_address: "ad@example.test", password: "a-long-password-2", role: "admin")
    post "/admin/session", params: { email_address: "ad@example.test", password: "a-long-password-2" }
    get "/booking/admin/visit_requests"
    assert_response :success
    assert_match "Ruth Hall", response.body
    assert_match "Open (1)", response.body

    get "/booking/admin/visit_requests/#{request.id}"
    assert_response :success
    assert_match "My private chemo note", response.body

    patch "/booking/admin/visit_requests/#{request.id}",
          params: { visit_request: { status: "booked", owner_note: "Thursday 2pm" } }
    assert_redirected_to "/booking/admin/visit_requests/#{request.id}"
    assert_equal "booked", request.reload.status
    assert_equal "Thursday 2pm", request.owner_note

    patch "/booking/admin/visit_requests/#{request.id}", params: { visit_request: { status: "nonsense" } }
    assert_response :unprocessable_entity
  end

  test "robots and the sitemap" do
    get "/robots.txt"
    assert_match "Disallow: /booking/admin", response.body
    get "/sitemap.xml"
    assert_match "/booking</loc>", response.body
  end
end
