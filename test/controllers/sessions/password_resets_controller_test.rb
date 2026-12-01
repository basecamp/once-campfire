require "test_helper"

class Sessions::PasswordResetsControllerTest < ActionDispatch::IntegrationTest
  test "resetting a password from the emailed link" do
    user = users(:david)
    other_session = sessions(:david_safari)

    get new_session_url
    assert_select "a[href='#{new_session_password_reset_path}']"

    get new_session_password_reset_url
    assert_response :success

    perform_enqueued_jobs do
      post session_password_resets_url, params: { email_address: user.email_address }
    end

    assert_redirected_to new_session_password_reset_url
    email = ActionMailer::Base.deliveries.last
    assert_equal [ user.email_address ], email.to
    reset_url = email.text_part.body.to_s[%r{http://\S+/session/password_resets/\S+}]

    get reset_url
    assert_response :success

    patch reset_url, params: { password: "a new secret123456" }

    assert_redirected_to root_url
    assert parsed_cookies.signed[:session_token]
    assert user.reload.authenticate("a new secret123456")
    assert_not Session.exists?(other_session.id)
    assert_equal 1, user.sessions.count
  end

  test "the emailed link uses the configured host, not the request's" do
    perform_enqueued_jobs do
      post session_password_resets_url, params: { email_address: users(:david).email_address },
        headers: { "Host" => "evil.example.org", "X-Forwarded-Host" => "evil.example.org" }
    end

    body = ActionMailer::Base.deliveries.last.text_part.body.to_s
    assert_includes body, "http://www.example.com/session/password_resets/"
    assert_not_includes body, "evil.example.org"
  end

  test "the link's token is filtered from the logged parameters" do
    token = users(:david).password_reset_token

    get session_password_reset_url(token)

    assert_equal "[FILTERED]", request.filtered_parameters["token"]
  end

  test "a reset link works only once" do
    user = users(:david)
    token = user.password_reset_token

    patch session_password_reset_url(token), params: { password: "a new secret123456" }
    patch session_password_reset_url(token), params: { password: "another secret123456" }

    assert_redirected_to new_session_password_reset_url
    assert user.reload.authenticate("a new secret123456")
  end

  test "a reset link expires" do
    user = users(:david)
    token = user.password_reset_token

    travel User::PASSWORD_RESET_TOKEN_EXPIRES_IN + 1.second do
      patch session_password_reset_url(token), params: { password: "a new secret123456" }
    end

    assert_redirected_to new_session_password_reset_url
    assert user.reload.authenticate("secret123456")
  end

  test "an invalid link asks for a new one" do
    get session_password_reset_url("not-a-token")

    assert_redirected_to new_session_password_reset_url
    follow_redirect!
    assert_select "p", text: "That link has expired. Ask for a new one."
  end

  test "a deactivated user's link doesn't work" do
    user = users(:david)
    token = user.password_reset_token
    user.update!(status: :deactivated)

    get session_password_reset_url(token)

    assert_redirected_to new_session_password_reset_url
  end

  test "asking for an unknown address looks the same as a known one" do
    assert_no_enqueued_emails do
      post session_password_resets_url, params: { email_address: "nobody@example.com" }
    end

    assert_redirected_to new_session_password_reset_url
    follow_redirect!
    assert_select "p", text: "Check your email for a link to choose a new password."
  end

  test "bots, deactivated and banned users aren't sent a link" do
    bot = users(:bender)
    bot.update!(email_address: "bender@example.com")
    deactivated = users(:kevin)
    deactivated.update!(status: :deactivated)
    banned = users(:jz)
    banned.update!(status: :banned)

    assert_no_enqueued_emails do
      post session_password_resets_url, params: { email_address: bot.email_address }
      post session_password_resets_url, params: { email_address: deactivated.email_address }
      post session_password_resets_url, params: { email_address: banned.email_address }
    end
  end

  test "asking for a link before the first run goes to the first run" do
    User.destroy_all

    get new_session_password_reset_url

    assert_redirected_to first_run_url
  end

  test "password resets are off when email isn't set up" do
    user = users(:david)
    ActionMailer::Base.perform_deliveries = false

    get new_session_url
    assert_select "a[href='#{new_session_password_reset_path}']", count: 0

    get new_session_password_reset_url
    assert_response :not_found

    assert_no_enqueued_emails do
      post session_password_resets_url, params: { email_address: user.email_address }
    end
    assert_response :not_found

    patch session_password_reset_url(user.password_reset_token), params: { password: "a new secret123456" }
    assert_response :not_found
    assert user.reload.authenticate("secret123456")
  ensure
    ActionMailer::Base.perform_deliveries = true
  end
end
