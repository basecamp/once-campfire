require "test_helper"

class Users::ProfilesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "show" do
    get user_profile_url

    assert_response :success
  end

  test "show includes install instructions for Edge" do
    get user_profile_url, headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/70.0.3538.102 Safari/537.36 Edge/18.18363" }

    assert_response :success
    assert_select ".pwa__instructions img[src*='install-edge']"
  end

  test "update email settings" do
    put user_profile_url, params: { user: { settings: { email_digests: "weekly" } } }

    assert_redirected_to user_profile_url
    assert_equal "weekly", users(:david).reload.email_digest_frequency
    assert users(:david).settings.email_notifications?

    put user_profile_url, params: { user: { settings: { email_digests: "never" } } }

    assert_redirected_to user_profile_url
    assert_equal "never", users(:david).reload.email_digest_frequency
    assert_nil users(:david).next_digest_at

    put user_profile_url, params: { user: { settings: { email_digests: "hourly" } } }

    assert_redirected_to user_profile_url
    assert_equal "never", users(:david).reload.email_digest_frequency
  end

  test "show offers only the emails the account sends" do
    get user_profile_url
    assert_select "select[name='user[settings][email_digests]'] option", count: 3

    accounts(:signal).update!(settings: { email_digests: false })
    get user_profile_url

    assert_select "input[type=hidden][name='user[settings][email_notifications]']"
    assert_select "select[name='user[settings][email_digests]']", count: 0

    ActionMailer::Base.perform_deliveries = false
    get user_profile_url
    assert_select "input[name^='user[settings]'], select[name^='user[settings]']", count: 0
  ensure
    ActionMailer::Base.perform_deliveries = true
  end

  test "update" do
    put user_profile_url, params: { user: { name: "John Doe", bio: "Acrobat" } }

    assert_redirected_to user_profile_url
    assert_equal "John Doe", users(:david).reload.name
    assert_equal "Acrobat", users(:david).bio
    assert_equal "david@37signals.com", users(:david).email_address
  end

  test "changing the password signs out the account's other devices but not this browser" do
    other_device = open_session
    other_device.post session_url, params: { email_address: users(:david).email_address, password: "secret123456" }
    other_device.get user_profile_url
    other_device.assert_response :success

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }
    assert_redirected_to user_profile_url

    other_device.get user_profile_url
    other_device.assert_redirected_to new_session_url
    get user_profile_url
    assert_response :success
    assert_equal 1, users(:david).sessions.count
  end

  test "changing the password signs this browser out when it changes again before its new session starts" do
    User.stubs(:uncached).returns(BCrypt::Password.create("someone else's secret", cost: BCrypt::Engine::MIN_COST))

    assert_changes -> { users(:david).sessions.count }, to: 0 do
      put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }
    end

    assert_redirected_to new_session_url
  end

  test "changing the password gives this browser a new session, so a copy of its cookie stops working" do
    copied_cookie = cookies[:session_token]

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }
    assert_not_equal copied_cookie, cookies[:session_token]

    copy = open_session
    copy.cookies[:session_token] = copied_cookie
    copy.get user_profile_url
    copy.assert_redirected_to new_session_url
  end

  test "changing the password along with the avatar still signs this browser back in and closes live connections" do
    remote_connections = mock
    remote_connections.expects(:disconnect).with(reconnect: true)
    ActionCable.server.stubs(:remote_connections).returns(mock.tap { |m| m.expects(:where).with(current_user: users(:david)).returns(remote_connections) })

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456", avatar: fixture_file_upload("moon.jpg", "image/jpeg") } }
    assert_redirected_to user_profile_url
    assert users(:david).reload.avatar.attached?

    get user_profile_url
    assert_response :success
  end

  test "changing the password closes the account's live connections" do
    remote_connections = mock
    remote_connections.expects(:disconnect).with(reconnect: true)
    ActionCable.server.stubs(:remote_connections).returns(mock.tap { |m| m.expects(:where).with(current_user: users(:david)).returns(remote_connections) })

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }

    assert_redirected_to user_profile_url
  end

  test "changing the password still signs out other sessions when the realtime service is unreachable" do
    other_session = users(:david).sessions.first
    ActionCable.server.stubs(:remote_connections).raises(RuntimeError.new("cable down"))

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }

    assert_redirected_to user_profile_url
    assert_not Session.exists?(other_session.id)
  end

  test "updating the profile without a new password leaves other sessions signed in" do
    ActionCable.server.expects(:remote_connections).never

    assert_no_difference -> { users(:david).sessions.count } do
      put user_profile_url, params: { user: { name: "David", password: "" } }
    end

    assert_redirected_to user_profile_url
  end

  test "changing the password with the current one" do
    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }

    assert_redirected_to user_profile_url
    assert_equal "✓", flash[:notice]
    assert users(:david).reload.authenticate("a new secret123456")
  end

  test "changing the password without the current one changes nothing" do
    assert_password_change_refused "Enter your current password to change your email address or password.",
      user: { name: "Someone else", password: "a new secret123456" }
  end

  test "changing the password with a wrong current one changes nothing" do
    assert_password_change_refused "That isn't your current password.",
      user: { name: "Someone else", password: "a new secret123456", password_challenge: "not my password" }
  end

  test "a new password needs the current one however the form spells it" do
    assert_password_change_refused "Enter your current password to change your email address or password.",
      user: { name: "Someone else", "password(1)" => "a new secret123456" }
  end

  test "changing the email address needs the current password" do
    put user_profile_url, params: { user: { email_address: "david@example.com" } }

    assert_redirected_to user_profile_url
    assert_equal "Enter your current password to change your email address or password.", flash[:alert]
    assert_equal "david@37signals.com", users(:david).reload.email_address

    put user_profile_url, params: { user: { email_address: "david@example.com", password_challenge: "not my password" } }

    assert_equal "That isn't your current password.", flash[:alert]
    assert_equal "david@37signals.com", users(:david).reload.email_address

    put user_profile_url, params: { user: { email_address: "david@example.com", password_challenge: "secret123456" } }

    assert_equal "✓", flash[:notice]
    assert_equal "david@example.com", users(:david).reload.email_address
  end

  test "changing the email address while email addresses are verified emails a link to the new one instead" do
    accounts(:signal).update!(settings: { verify_email_addresses: true })

    assert_enqueued_email_with UsersMailer, :email_address_change, args: [ users(:david), "david@37signals.com", "david@example.com" ] do
      assert_enqueued_email_with UsersMailer, :email_address_change_notice, args: [ users(:david), "david@37signals.com", "david@example.com" ] do
        put user_profile_url, params: { user: { name: "Dave", email_address: "david@example.com", password_challenge: "secret123456" } }
      end
    end

    assert_redirected_to user_profile_url
    assert_equal "Check david@example.com for a link to confirm your new email address.", flash[:notice]
    assert_equal "Dave", users(:david).reload.name
    assert_equal "david@37signals.com", users(:david).email_address

    follow_redirect!
    assert_includes response.body, "Check <strong>david@example.com</strong> for a link to confirm it"
  end

  test "changing the email address while email addresses are verified still needs the current password" do
    accounts(:signal).update!(settings: { verify_email_addresses: true })

    assert_no_enqueued_emails do
      put user_profile_url, params: { user: { name: "Dave", email_address: "david@example.com" } }
      assert_equal "Enter your current password to change your email address or password.", flash[:alert]

      put user_profile_url, params: { user: { name: "Dave", email_address: "david@example.com", password_challenge: "not my password" } }
      assert_equal "That isn't your current password.", flash[:alert]
    end

    assert_equal "David", users(:david).reload.name
    assert_equal "david@37signals.com", users(:david).email_address
  end

  test "changing the email address while email addresses are verified sends nothing to anything but one plain address" do
    accounts(:signal).update!(settings: { verify_email_addresses: true })

    assert_no_enqueued_emails do
      put user_profile_url, params: { user: { email_address: "a@example.com, b@example.com", password_challenge: "secret123456" } }
    end

    assert_equal "Email address is invalid", flash[:alert]
    assert_equal "david@37signals.com", users(:david).reload.email_address
  end

  test "changing the password along with the email address while email addresses are verified" do
    accounts(:signal).update!(settings: { verify_email_addresses: true })

    assert_enqueued_email_with UsersMailer, :email_address_change, args: [ users(:david), "david@37signals.com", "david@example.com" ] do
      put user_profile_url, params: { user: { email_address: "david@example.com", password: "a new secret123456", password_challenge: "secret123456" } }
    end

    assert users(:david).reload.authenticate("a new secret123456")
    assert_equal "david@37signals.com", users(:david).email_address
    get user_profile_url
    assert_response :success
  end

  test "editing the profile with the same email address doesn't need the current password" do
    put user_profile_url, params: { user: { name: "Dave", email_address: "david@37signals.com", password_challenge: "" } }

    assert_equal "✓", flash[:notice]
    assert_equal "Dave", users(:david).reload.name
  end

  test "editing the profile with an empty current password doesn't need it" do
    put user_profile_url, params: { user: { name: "Dave", password: "", password_challenge: "" } }

    assert_redirected_to user_profile_url
    assert_equal "Dave", users(:david).reload.name
  end

  test "editing the profile without changing the password doesn't need the current one" do
    put user_profile_url, params: { user: { name: "Dave", bio: "Acrobat", password: "" } }

    assert_redirected_to user_profile_url
    assert_equal "Dave", users(:david).reload.name
    assert users(:david).authenticate("secret123456")
  end

  test "attempts to change the password are rate limited like signing in" do
    Users::ProfilesController.cache_store.stubs(:increment).returns(11)

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }
    assert_redirected_to user_profile_url
    assert_equal "Too many attempts. Try again in a few minutes.", flash[:alert]
    assert users(:david).reload.authenticate("secret123456")

    put user_profile_url, params: { user: { password: "a new secret123456" } }
    assert_equal "Enter your current password to change your email address or password.", flash[:alert]

    put user_profile_url, params: { user: { name: "Dave" } }
    assert_equal "Dave", users(:david).reload.name
  end

  test "any current password sent counts toward the rate limit, however blank it looks" do
    Users::ProfilesController.cache_store.stubs(:increment).returns(11)

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: " " } }
    assert_equal "Too many attempts. Try again in a few minutes.", flash[:alert]
  end

  test "a current password that isn't text is no current password" do
    [ false, [], {}, 0 ].each do |challenge|
      put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: challenge } }, as: :json

      assert_redirected_to user_profile_url
      assert_equal "Enter your current password to change your email address or password.", flash[:alert]
      assert users(:david).reload.authenticate("secret123456")
    end
  end

  test "changing the password removes the other devices' push subscriptions, and this browser can register its own again" do
    stub_web_push_dns_resolution
    endpoint = push_subscriptions(:david_chrome).attributes.slice("endpoint", "p256dh_key", "auth_key")

    put user_profile_url, params: { user: { password: "a new secret123456", password_challenge: "secret123456" } }
    assert_empty users(:david).push_subscriptions

    post user_push_subscriptions_url, params: { push_subscription: endpoint }
    assert_response :ok
    assert_equal [ endpoint["endpoint"] ], users(:david).push_subscriptions.pluck(:endpoint)
  end

  test "updates are limited to the current user" do
    put user_profile_url(users(:jason)), params: { user: { name: "John Doe" } }

    assert_equal "Jason", users(:jason).reload.name
  end

  test "an avatar with more pixels than the limit isn't saved" do
    put user_profile_url, params: { user: { avatar: fixture_file_upload("oversized.png", "image/png") } }

    assert_redirected_to user_profile_url
    assert_equal "Avatar is too large or can't be read", flash[:alert]
    assert_not users(:david).reload.avatar.attached?
  end

  private
    def assert_password_change_refused(alert, params)
      other_device = open_session
      other_device.post session_url, params: { email_address: users(:david).email_address, password: "secret123456" }
      ActionCable.server.expects(:remote_connections).never

      assert_no_changes -> { [ Session.count, Push::Subscription.count ] } do
        put user_profile_url, params: params
      end

      assert_redirected_to user_profile_url
      assert_equal alert, flash[:alert]
      assert users(:david).reload.authenticate("secret123456")
      assert_equal "David", users(:david).name
      other_device.get user_profile_url
      other_device.assert_response :success
    end
end
