require "test_helper"

class NotificationsMailerTest < ActionMailer::TestCase
  test "missed messages from one direct" do
    message = rooms(:david_and_jason).messages.create! body: "Lunch?", client_message_id: "lunch", creator: users(:jason)
    email = NotificationsMailer.missed_messages(users(:david), [ message ])

    assert_equal [ "david@37signals.com" ], email.to
    assert_equal "Jason sent you 1 message", email.subject
    assert_includes email.html_part.body.to_s, %(href="http://www.example.com/rooms/#{rooms(:david_and_jason).id}")
    assert_includes email.text_part.body.to_s, "Jason: Lunch?"

    token = email["List-Unsubscribe"].value[%r{/unsubscribes/([^?]+)\?from=notifications}, 1]
    assert_equal users(:david), User.find_by_token_for(:email_unsubscribe, token)
  end

  test "missed messages highlights mentions" do
    message = rooms(:designers).messages.create! body: "Hey #{mention_attachment_for(:kevin)}", client_message_id: "earth", creator: users(:david)
    email = NotificationsMailer.missed_messages(users(:kevin), [ message, messages(:third) ])

    assert_equal "2 new messages in Designers", email.subject
    assert_includes email.html_part.body.to_s, "mentioned you"
  end

  test "digest links to each room and to earlier messages it leaves out" do
    memberships(:kevin_designers).update!(unread_at: 2.days.ago)
    rooms(:designers).messages.create! body: "One more", client_message_id: "more", creator: users(:jz)
    email = NotificationsMailer.digest(EmailDigest.new(users(:kevin), since: 1.day.ago))

    assert_equal "4 new messages in #{accounts(:signal).name}", email.subject
    assert_includes email.html_part.body.to_s, %(href="http://www.example.com/rooms/#{rooms(:designers).id}/@#{messages(:second).id}")
    assert_includes email.text_part.body.to_s, "Designers (4 new messages)"
    assert_includes email["List-Unsubscribe"].value, "from=digests"
  end
end
