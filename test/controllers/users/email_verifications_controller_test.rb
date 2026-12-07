require "test_helper"

class Users::EmailVerificationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @join_code = accounts(:signal).join_code
    accounts(:signal).update!(settings: { verify_email_addresses: true })
  end

  test "new" do
    get join_email_verification_url(@join_code)
    assert_response :success
  end

  test "create emails a link to finish signing up" do
    assert_enqueued_email_with UsersMailer, :email_verification, args: [ "new@example.com", @join_code ] do
      post join_email_verification_url(@join_code), params: { email_address: "new@example.com" }
    end

    assert_redirected_to join_email_verification_url(@join_code)
    assert_equal "Check your email for a link to finish signing up.", flash[:notice]
  end

  test "create tells someone who already has an account to sign in instead, and says the same as for anyone else" do
    assert_enqueued_email_with UsersMailer, :existing_account, args: [ users(:david) ] do
      post join_email_verification_url(@join_code), params: { email_address: users(:david).email_address }
    end

    assert_redirected_to join_email_verification_url(@join_code)
    assert_equal "Check your email for a link to finish signing up.", flash[:notice]
  end

  test "create sends to the address alone, however it's typed" do
    assert_enqueued_email_with UsersMailer, :email_verification, args: [ "new@example.com", @join_code ] do
      post join_email_verification_url(@join_code), params: { email_address: "  New@Example.com " }
    end

    assert_enqueued_email_with UsersMailer, :existing_account, args: [ users(:david) ] do
      post join_email_verification_url(@join_code), params: { email_address: users(:david).email_address.upcase }
    end
  end

  test "create sends nothing to anything but one email address" do
    [ "new@example.com, other@example.org", "Someone <new@example.com>", "not an address" ].each do |email_address|
      assert_no_enqueued_emails do
        post join_email_verification_url(@join_code), params: { email_address: email_address }
      end

      assert_redirected_to join_email_verification_url(@join_code)
      assert_equal "Enter an email address like name@example.com.", flash[:alert]
    end
  end

  test "create stops sending past the rate limit" do
    Users::EmailVerificationsController.cache_store.stubs(:increment).returns(11)

    assert_no_enqueued_emails do
      post join_email_verification_url(@join_code), params: { email_address: "new@example.com" }
    end
    assert_equal "Too many requests. Try again in a few minutes.", flash[:alert]
  end

  test "requires the join code" do
    get join_email_verification_url("not")
    assert_response :not_found

    assert_no_enqueued_emails do
      post join_email_verification_url("not"), params: { email_address: "new@example.com" }
    end
    assert_response :not_found
  end

  test "with email verification off, goes straight to signing up" do
    accounts(:signal).update!(settings: { verify_email_addresses: false })

    assert_no_enqueued_emails do
      post join_email_verification_url(@join_code), params: { email_address: "new@example.com" }
    end
    assert_redirected_to join_url(@join_code)
  end

  test "signed in people don't need it" do
    sign_in :david

    get join_email_verification_url(@join_code)
    assert_redirected_to root_url
  end
end
