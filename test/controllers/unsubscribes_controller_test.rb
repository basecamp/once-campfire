require "test_helper"

class UnsubscribesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @token = users(:kevin).generate_token_for(:email_unsubscribe)
  end

  test "show asks before unsubscribing" do
    get unsubscribe_url(@token, from: :digests)

    assert_response :success
    assert_select "form[action=?]", unsubscribe_path(@token, from: :digests)
    assert users(:kevin).reload.settings.email_digests?
  end

  test "create turns off only the emails the link came from, without signing in" do
    post unsubscribe_url(@token, from: :notifications)

    assert_redirected_to unsubscribe_url(@token, from: :notifications)
    assert_not users(:kevin).reload.settings.email_notifications?
    assert users(:kevin).settings.email_digests?
  end

  test "an unknown token or email is not found" do
    post unsubscribe_url("nope", from: :notifications)
    assert_response :not_found

    post unsubscribe_url(@token, from: :everything)
    assert_response :not_found
    assert users(:kevin).reload.settings.email_notifications?
  end
end
