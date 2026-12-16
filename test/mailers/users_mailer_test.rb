require "test_helper"

class UsersMailerTest < ActionMailer::TestCase
  test "email verification" do
    join_code = accounts(:signal).join_code
    email = UsersMailer.email_verification("new@example.com", join_code)

    assert_equal [ "new@example.com" ], email.to
    assert_equal [ "campfire@example.com" ], email.from
    assert_equal "Finish joining #{accounts(:signal).name}", email.subject

    join_url = email.text_part.body.to_s[%r{http://www\.example\.com/join/#{join_code}\?verification_token=\S+}]
    token = Rack::Utils.parse_query(URI.parse(join_url).query)["verification_token"]
    assert_equal "new@example.com", User.email_address_verified_by(token)
    assert_includes email.html_part.body.to_s, %(href="#{ERB::Util.html_escape(join_url)}")
    assert_includes email.text_part.body.to_s, "This link will work for 1 day."
  end

  test "email address change" do
    email = UsersMailer.email_address_change(users(:david), "david@37signals.com", "david@example.com")

    assert_equal [ "david@example.com" ], email.to
    assert_equal "Confirm your new email address for #{accounts(:signal).name}", email.subject

    change_url = email.text_part.body.to_s[%r{http://www\.example\.com/users/me/email_address_changes/\S+}]
    email_address_change = User::EmailAddressChange.find_by_token(change_url.split("/").last)
    assert_equal users(:david), email_address_change.user
    assert_equal "david@example.com", email_address_change.email_address
    assert_includes email.html_part.body.to_s, %(href="#{ERB::Util.html_escape(change_url)}")
    assert_includes email.text_part.body.to_s, "This link will work for 1 day."
  end

  test "email address change sent after the address changed some other way" do
    users(:david).update!(email_address: "dave@example.com")
    email = UsersMailer.email_address_change(users(:david), "david@37signals.com", "david@example.com")

    change_url = email.text_part.body.to_s[%r{http://www\.example\.com/users/me/email_address_changes/\S+}]
    assert_nil User::EmailAddressChange.find_by_token(change_url.split("/").last)
  end

  test "email address change notice goes to the previous address" do
    users(:david).update!(email_address: "dave@example.com")
    email = UsersMailer.email_address_change_notice(users(:david), "david@37signals.com", "david@example.com")

    assert_equal [ "david@37signals.com" ], email.to
    assert_equal "Someone asked to change your email address on #{accounts(:signal).name}", email.subject
    assert_includes email.text_part.body.to_s, "to david@example.com."
    assert_includes email.html_part.body.to_s, %(href="http://www.example.com/users/me/profile")
    assert_includes email.text_part.body.to_s, "http://www.example.com/users/me/profile"
  end

  test "existing account" do
    email = UsersMailer.existing_account(users(:david))

    assert_equal [ "david@37signals.com" ], email.to
    assert_equal "You already have an account on #{accounts(:signal).name}", email.subject
    assert_includes email.html_part.body.to_s, %(href="http://www.example.com/session/new?email_address=david%4037signals.com")
    assert_includes email.text_part.body.to_s, "http://www.example.com/session/password_resets/new"
  end
end
