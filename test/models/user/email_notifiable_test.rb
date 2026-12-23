require "test_helper"

class User::EmailNotifiableTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "deliver email notifications emails the missed messages once" do
    user = users(:jason)
    user.email_notifications.create!(room: rooms(:designers), message: messages(:third), created_at: 16.minutes.ago)
    user.email_notifications.create!(room: rooms(:watercooler), message: messages(:fourth))

    assert_emails 1 do
      user.deliver_email_notifications
    end
    assert_not user.email_notifications.exists?

    email = ActionMailer::Base.deliveries.last
    assert_equal [ "jason@37signals.com" ], email.to
    assert_equal "2 new messages in 2 conversations", email.subject

    assert_no_emails { user.deliver_email_notifications }
  end

  test "deliver email notifications waits until the oldest pending notification is due" do
    user = users(:jason)
    user.email_notifications.create!(room: rooms(:designers), message: messages(:third), created_at: 5.minutes.ago)

    assert_no_emails { user.deliver_email_notifications }
    assert user.email_notifications.exists?
  end

  test "deliver email notifications sends at most one email an interval" do
    user = users(:jason)
    user.email_notifications.create!(room: rooms(:designers), message: messages(:third), created_at: 16.minutes.ago)
    assert_emails(1) { user.deliver_email_notifications }

    travel 1.hour
    user.email_notifications.create!(room: rooms(:watercooler), message: messages(:fourth), created_at: 16.minutes.ago)
    assert_no_emails { user.deliver_email_notifications }
    assert user.email_notifications.exists?

    travel 1.hour + 1.minute
    assert_emails(1) { user.deliver_email_notifications }
    assert_equal "1 new message in All Talk", ActionMailer::Base.deliveries.last.subject
  end

  test "deliver email notifications leaves out rooms the person has left and sends nothing when they turned emails off" do
    user = users(:jason)
    user.email_notifications.create!(room: rooms(:designers), message: messages(:third), created_at: 16.minutes.ago)
    memberships(:jason_designers).update!(involvement: :invisible)

    assert_no_emails { user.deliver_email_notifications }
    assert_not user.email_notifications.exists?

    user.email_notifications.create!(room: rooms(:watercooler), message: messages(:fourth), created_at: 16.minutes.ago)
    user.update!(settings: { email_notifications: false })

    assert_no_emails { user.deliver_email_notifications }
    assert_not user.email_notifications.exists?
  end

  test "deliver digest sends what's unread once a day" do
    travel_to Time.utc(2026, 12, 9, 9)
    user = users(:kevin)
    memberships(:kevin_designers).update!(unread_at: 2.hours.ago)

    assert_emails 1 do
      user.deliver_digest
    end
    assert_equal Time.current, user.reload.digested_at
    assert_equal Time.utc(2026, 12, 10, 8), user.next_digest_at

    email = ActionMailer::Base.deliveries.last
    assert_equal "3 new messages in #{accounts(:signal).name}", email.subject
    assert_equal "List-Unsubscribe=One-Click", email["List-Unsubscribe-Post"].value

    assert_no_emails { user.deliver_digest }

    travel_to Time.utc(2026, 12, 10, 8)
    assert_emails(1) { user.deliver_digest }
  end

  test "digest is scheduled for 8 in the morning in the person's time zone, including non-whole-hour offsets" do
    user = users(:kevin)

    travel_to Time.utc(2026, 12, 9, 22, 30) # 7:30 on Dec 10 in Tokyo (UTC+9)
    user.update!(settings: { time_zone: "Asia/Tokyo" })
    assert_equal Time.utc(2026, 12, 9, 23, 0), user.next_digest_at
    assert_not user.digest_due?

    travel 30.minutes # 8:00 in Tokyo
    assert user.digest_due?

    travel_to Time.utc(2026, 12, 10, 2, 15) # 7:45 in Kolkata (UTC+5:30)
    user.update!(settings: { time_zone: "Asia/Kolkata" })
    assert_equal Time.utc(2026, 12, 10, 2, 30), user.next_digest_at
    assert_not user.digest_due?

    travel 15.minutes # 8:00 in Kolkata
    assert user.digest_due?
  end

  test "weekly digest is scheduled for Monday at 8 in the morning" do
    user = users(:kevin)
    memberships(:kevin_designers).update!(unread_at: 2.days.ago)

    travel_to Time.utc(2026, 12, 9, 9) # Wednesday
    user.update!(settings: { email_digests: "weekly" })
    assert_equal Time.utc(2026, 12, 14, 8), user.next_digest_at # Monday Dec 14
    assert_not user.digest_due?

    travel_to Time.utc(2026, 12, 14, 8)
    assert user.digest_due?
    assert_emails(1) { user.deliver_digest }
    assert_equal Time.utc(2026, 12, 21, 8), user.reload.next_digest_at
    assert_not user.digest_due?
  end

  test "no digest until the person's browser has reported their time zone" do
    travel_to Time.utc(2026, 12, 9, 9)
    user = users(:kevin)
    user.update!(settings: { time_zone: nil })
    memberships(:kevin_designers).update!(unread_at: 2.hours.ago)

    assert_nil user.time_zone
    assert_nil user.next_digest_at
    assert_not user.digest_due?
    assert_no_emails { user.deliver_digest }

    user.update!(settings: { time_zone: "Europe/Zagreb" })
    assert_equal ActiveSupport::TimeZone["Europe/Zagreb"], user.time_zone
    # 10:00 in Zagreb, so the first digest waits for tomorrow at 8:00 CET (07:00 UTC)
    assert_equal Time.utc(2026, 12, 10, 7), user.next_digest_at
    assert_not user.digest_due?

    travel_to Time.utc(2026, 12, 10, 7)
    assert user.digest_due?
  end

  test "unrelated profile updates leave next_digest_at alone, and deactivating clears it" do
    user = users(:kevin)
    original_next_digest_at = user.next_digest_at

    user.update!(name: "Kev", settings: { email_notifications: false })
    assert_equal original_next_digest_at, user.reload.next_digest_at

    user.deactivate
    assert_nil user.reload.next_digest_at
  end

  test "deliver digest sends nothing when everything's read or digests are off" do
    travel_to Time.utc(2026, 12, 9, 9)
    user = users(:kevin)

    assert_no_emails { user.deliver_digest }
    assert_not_nil user.reload.digested_at

    memberships(:kevin_designers).update!(unread_at: 2.hours.ago)
    user.update!(digested_at: 2.days.ago, settings: { email_digests: "never" })

    assert_nil user.next_digest_at
    assert_no_emails { user.deliver_digest }
  end
end
