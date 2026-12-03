require "test_helper"

class PasswordsMailerTest < ActionMailer::TestCase
  test "reset" do
    email = PasswordsMailer.reset(users(:david))

    assert_equal [ "david@37signals.com" ], email.to
    assert_equal [ "campfire@example.com" ], email.from
    assert_equal "Reset your Campfire password", email.subject

    reset_url = email.text_part.body.to_s[%r{http://www\.example\.com/session/password_resets/\S+}]
    token = reset_url.split("/").last
    assert_equal users(:david), User.find_by_password_reset_token(token)
    assert_includes email.html_part.body.to_s, %(href="#{reset_url}")
    assert_includes email.text_part.body.to_s, "The link works for 15 minutes."
  end
end
