require "test_helper"

class User::NotifiableTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "deliver notifications emails the missed messages once" do
    user = users(:jason)
    user.notifications.create!(room: rooms(:designers), message: messages(:third))
    user.notifications.create!(room: rooms(:watercooler), message: messages(:fourth))

    assert_emails 1 do
      user.deliver_notifications
    end
    assert_not user.notifications.exists?

    email = ActionMailer::Base.deliveries.last
    assert_equal [ "jason@37signals.com" ], email.to
    assert_equal "2 new messages in 2 conversations", email.subject

    assert_no_emails { user.deliver_notifications }
  end

  test "deliver notifications leaves out rooms the person has left and sends nothing when they turned emails off" do
    user = users(:jason)
    user.notifications.create!(room: rooms(:designers), message: messages(:third))
    memberships(:jason_designers).update!(involvement: :invisible)

    assert_no_emails { user.deliver_notifications }
    assert_not user.notifications.exists?

    user.notifications.create!(room: rooms(:watercooler), message: messages(:fourth))
    user.update!(settings: { email_notifications: false })

    assert_no_emails { user.deliver_notifications }
    assert_not user.notifications.exists?
  end

  test "deliver digest sends what's unread once a day" do
    travel_to Time.utc(2026, 12, 9, 9)
    user = users(:kevin)
    memberships(:kevin_designers).update!(unread_at: 2.hours.ago)

    assert_emails 1 do
      user.deliver_digest
    end
    assert_equal Time.current, user.reload.digested_at

    email = ActionMailer::Base.deliveries.last
    assert_equal "3 new messages in #{accounts(:signal).name}", email.subject
    assert_equal "List-Unsubscribe=One-Click", email["List-Unsubscribe-Post"].value

    assert_no_emails { user.deliver_digest }

    travel 1.day
    assert_emails(1) { user.deliver_digest }
  end

  test "digest is due from 8 in the morning where the person is" do
    user = users(:kevin)
    user.update!(settings: { time_zone: "Asia/Tokyo" })

    travel_to Time.utc(2026, 12, 9, 22, 30) # 7:30 in Tokyo
    assert_not user.digest_due?

    travel 1.hour
    assert user.digest_due?

    user.update!(digested_at: Time.current)
    assert_not user.digest_due?

    travel 23.hours # 7:30 the next day
    assert_not user.digest_due?
    travel 1.hour
    assert user.digest_due?
  end

  test "time zone falls back to the app's for people whose browser hasn't reported one" do
    assert_equal Time.zone, users(:kevin).time_zone

    users(:kevin).update!(settings: { time_zone: "Europe/Zagreb" })
    assert_equal ActiveSupport::TimeZone["Europe/Zagreb"], users(:kevin).time_zone
  end

  test "deliver digest sends nothing when everything's read or digests are off" do
    travel_to Time.utc(2026, 12, 9, 9)
    user = users(:kevin)

    assert_no_emails { user.deliver_digest }
    assert_not_nil user.reload.digested_at

    memberships(:kevin_designers).update!(unread_at: 2.hours.ago)
    user.update!(digested_at: 2.days.ago, settings: { email_digests: false })

    assert_no_emails { user.deliver_digest }
  end
end
