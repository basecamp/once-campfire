require "test_helper"

class UsersMailerTest < ActionMailer::TestCase
  test "email verification" do
    join_code = accounts(:signal).join_code
    email = UsersMailer.email_verification("new@example.com", join_code)

    assert_equal [ "new@example.com" ], email.to
    assert_equal [ "campfire@example.com" ], email.from
    assert_equal "Finish joining #{accounts(:signal).name} on Campfire", email.subject

    join_url = email.text_part.body.to_s[%r{http://www\.example\.com/join/#{join_code}\?verification=\S+}]
    token = Rack::Utils.parse_query(URI.parse(join_url).query)["verification"]
    assert_equal "new@example.com", User.email_address_verified_by(token)
    assert_includes email.html_part.body.to_s, %(href="#{ERB::Util.html_escape(join_url)}")
    assert_includes email.text_part.body.to_s, "The link works for 1 day."
  end
end
