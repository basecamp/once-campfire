require "test_helper"

class UnsubscribesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @token = users(:kevin).generate_token_for(:email_unsubscribe)
  end

  test "show asks before unsubscribing" do
    get unsubscribe_url(@token, from: :digests)

    assert_response :success
    assert_select "form[action=?]", unsubscribe_path(@token, from: :digests)
    assert users(:kevin).reload.email_digest_enabled?
  end

  test "create turns off only the emails the link came from, without signing in" do
    post unsubscribe_url(@token, from: :notifications)

    assert_redirected_to unsubscribe_url(@token, from: :notifications)
    assert_not users(:kevin).reload.settings.email_notifications?
    assert users(:kevin).email_digest_enabled?

    post unsubscribe_url(@token, from: :digests)

    assert_redirected_to unsubscribe_url(@token, from: :digests)
    assert_equal "never", users(:kevin).reload.email_digest_frequency
    assert_nil users(:kevin).next_digest_at

    follow_redirect!
    assert_select "form[action=?]", unsubscribe_path(@token, from: :digests), count: 0
    assert_includes response.body, "You're unsubscribed."
  end

  test "an unknown token or email is not found" do
    post unsubscribe_url("nope", from: :notifications)
    assert_response :not_found

    post unsubscribe_url(@token, from: :everything)
    assert_response :not_found
    assert users(:kevin).reload.settings.email_notifications?
  end

  test "the link stops working once the address changes" do
    users(:kevin).update!(email_address: "kevin@example.com")

    post unsubscribe_url(@token, from: :notifications)
    assert_response :not_found
    assert users(:kevin).reload.settings.email_notifications?
  end

  test "one-click unsubscribe POST works over HTTPS without browser headers, while cross-site POST without it is rejected" do
    ActionController::Base.allow_forgery_protection = true

    assert_raises ActionController::InvalidCrossOriginRequest do
      post unsubscribe_url(@token, from: :digests), headers: { "HTTPS" => "on", "Sec-Fetch-Site" => "cross-site", "Origin" => "https://evil.example" }
    end
    assert users(:kevin).reload.email_digest_enabled?

    post unsubscribe_url(@token, from: :digests), params: { "List-Unsubscribe" => "One-Click" }, headers: { "HTTPS" => "on" }
    assert_redirected_to unsubscribe_url(@token, from: :digests, protocol: "https")
    assert_equal "never", users(:kevin).reload.email_digest_frequency
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
