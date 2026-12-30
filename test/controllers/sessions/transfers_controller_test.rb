require "test_helper"

class Sessions::TransfersControllerTest < ActionDispatch::IntegrationTest
  test "show renders when not signed in" do
    get session_transfer_url("some-token")

    assert_response :success
    assert_select "form[data-controller='auto-submit']", count: 1
    assert_select "input[name='_method'][value='put']", count: 1
    assert_equal response.body.scan(/<form\b/).size, response.body.scan("</form>").size
    assert_match(/<form\b[^>]*data-controller="auto-submit"[^>]*>(?:\s*<input\b[^>]*>)*\s*<\/form>/, response.body)
  end

  test "update establishes a session when the code is valid" do
    user = users(:david)

    put session_transfer_url(user.transfer_id)

    assert_redirected_to root_url
    assert parsed_cookies.signed[:session_token]
  end

  test "show sends someone already signed in to the root" do
    sign_in :kevin

    get session_transfer_url(users(:david).transfer_id)

    assert_redirected_to root_url
  end

  test "update keeps someone already signed in on their own account" do
    sign_in :kevin

    assert_no_difference -> { Session.count } do
      put session_transfer_url(users(:david).transfer_id)
    end

    assert_redirected_to root_url
    assert_equal users(:kevin), Session.find_by(token: parsed_cookies.signed[:session_token]).user
  end

  test "the link's token is filtered from the logged parameters" do
    put session_transfer_url(users(:david).transfer_id)

    assert_equal "[FILTERED]", request.filtered_parameters["token"]
  end

  test "update rejects a link made before the password changed" do
    user = users(:david)
    transfer_id = user.transfer_id
    user.update!(password: "a new secret123456")

    put session_transfer_url(transfer_id)

    assert_response :bad_request
    assert_nil parsed_cookies.signed[:session_token]
  end

  test "update is refused when the password changes after the link was checked" do
    user = users(:david)
    transfer_id = user.transfer_id
    stale = User.find(user.id)
    User.find(user.id).update!(password: "a new secret123456")
    User.stubs(:find_by_transfer_id).with(transfer_id).returns(stale)

    assert_no_difference -> { Session.count } do
      put session_transfer_url(transfer_id)
    end

    assert_response :bad_request
    assert_nil parsed_cookies.signed[:session_token]
  end

  test "update is refused when the user is banned after the link was checked" do
    user = users(:kevin)
    transfer_id = user.transfer_id
    stale = User.find(user.id)
    User.find(user.id).ban
    User.stubs(:find_by_transfer_id).with(transfer_id).returns(stale)

    assert_no_difference -> { Session.count } do
      put session_transfer_url(transfer_id)
    end

    assert_response :bad_request
    assert_nil parsed_cookies.signed[:session_token]
  end
end
