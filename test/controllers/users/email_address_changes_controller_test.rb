require "test_helper"

class Users::EmailAddressChangesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @token = User::EmailAddressChange.new(users(:david), "david@example.com").token
  end

  test "show" do
    sign_in :david
    get user_email_address_change_url(@token)

    assert_response :success
    assert_select "p", text: /from david@37signals.com\s+to david@example.com\?/
    assert_select "form[action='#{user_email_address_change_path(@token)}'] input[name=_method][value=patch]"
    assert_select "a[href='#{user_profile_path}']"
  end

  test "update changes the email address, once" do
    sign_in :david
    put user_email_address_change_url(@token)

    assert_redirected_to user_profile_url
    assert_equal "david@example.com", users(:david).reload.email_address

    put user_email_address_change_url(@token)
    assert_equal "That link has expired. Change your email address again for a new one.", flash[:alert]
  end

  test "asks to sign in first, then comes back to the link" do
    get user_email_address_change_url(@token)
    assert_redirected_to new_session_url

    post session_url, params: { email_address: "david@37signals.com", password: "secret123456" }
    assert_redirected_to user_email_address_change_url(@token)
  end

  test "a link for someone else changes nothing" do
    sign_in :jason
    put user_email_address_change_url(@token)

    assert_redirected_to user_profile_url
    assert_equal "That link has expired. Change your email address again for a new one.", flash[:alert]
    assert_equal "david@37signals.com", users(:david).reload.email_address
    assert_equal "jason@37signals.com", users(:jason).reload.email_address
  end

  test "an expired link changes nothing" do
    sign_in :david

    travel User::EmailAddressChange::EXPIRES_IN + 1.minute do
      get user_email_address_change_url(@token)
    end

    assert_redirected_to user_profile_url
    assert_equal "That link has expired. Change your email address again for a new one.", flash[:alert]
  end

  test "a link stops working once the email address changes some other way" do
    sign_in :david
    users(:david).update!(email_address: "dave@example.com")

    put user_email_address_change_url(@token)

    assert_equal "That link has expired. Change your email address again for a new one.", flash[:alert]
    assert_equal "dave@example.com", users(:david).reload.email_address
  end

  test "an address someone else took in the meantime" do
    sign_in :david
    users(:jason).update!(email_address: "david@example.com")

    put user_email_address_change_url(@token)

    assert_redirected_to user_profile_url
    assert_equal "Someone else already uses david@example.com.", flash[:alert]
    assert_equal "david@37signals.com", users(:david).reload.email_address
  end
end
