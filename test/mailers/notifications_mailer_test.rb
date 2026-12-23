require "test_helper"

class NotificationsMailerTest < ActionMailer::TestCase
  test "missed messages from one direct" do
    message = rooms(:david_and_jason).messages.create! body: "Lunch?", client_message_id: "lunch", creator: users(:jason)
    email = NotificationsMailer.missed_messages(users(:david), [ message ])

    assert_equal [ "david@37signals.com" ], email.to
    assert_equal "Jason sent you 1 message", email.subject
    assert_includes email.html_part.body.to_s, %(href="http://www.example.com/rooms/#{rooms(:david_and_jason).id}")
    assert_includes email.text_part.body.to_s, "Jason: Lunch?"

    token = email["List-Unsubscribe"].value[%r{/email_unsubscribes/([^?]+)\?from=missed_messages}, 1]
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

  test "digest reflects weekly cadence and notes omitted rooms when capped" do
    user = users(:kevin)
    user.update!(settings: { email_digests: "weekly" })

    12.times do |i|
      room = Rooms::Open.create!(name: "Room #{i}", creator: users(:david))
      room.memberships.grant_to([ users(:david), user ])
      room.messages.create!(body: "Hello #{i}", client_message_id: "mail-cap-#{i}", creator: users(:david), created_at: 10.minutes.ago)
      room.memberships.find_by!(user: user).update!(unread_at: 1.hour.ago)
    end

    email = NotificationsMailer.digest(EmailDigest.new(user, since: 1.week.ago))
    assert_includes email.html_part.body.to_s, "12 new messages in 12 conversations"
    assert_includes email.html_part.body.to_s, "And 2 more unread conversations."
    assert_includes email.html_part.body.to_s, "each Monday morning"
    assert_includes email.text_part.body.to_s, "And 2 more unread conversations:"
  end

  test "caps long multi-line messages to a short single-line excerpt" do
    odyssey = Array.new(50) { |i| "Sing to me of the man, Muse, the man of twists and turns #{i}" }.join("\n\n")
    message = rooms(:designers).messages.create!(body: odyssey, client_message_id: "odyssey", creator: users(:david))
    memberships(:kevin_designers).update!(unread_at: 1.hour.ago)

    digest_email = NotificationsMailer.digest(EmailDigest.new(users(:kevin), since: 1.day.ago))
    missed_email = NotificationsMailer.missed_messages(users(:kevin), [ message ])

    [ digest_email, missed_email ].each do |email|
      assert_includes email.html_part.body.to_s, "Sing to me of the man, Muse"
      assert_not_includes email.html_part.body.to_s, "twists and turns 10"
      assert_includes email.text_part.body.to_s, "…"
      assert_not_includes email.text_part.body.to_s, "twists and turns 10"
    end
  end
end
