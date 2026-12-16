require "test_helper"

class EmailDigestTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "entries cover messages from others since the later of the room's first unread message and the last digest" do
    memberships(:kevin_designers).update!(unread_at: 50.minutes.ago)

    digest = EmailDigest.new(users(:kevin), since: 1.day.ago)
    assert_equal [ rooms(:designers) ], digest.entries.map(&:room)
    assert_equal messages(:second, :third), digest.entries.first.previews
    assert_equal 2, digest.messages_count

    digest = EmailDigest.new(users(:kevin), since: 10.minutes.ago)
    assert_equal [ messages(:third) ], digest.entries.first.previews
  end

  test "entries leave out rooms the person has muted and their own messages, and put directs first" do
    memberships(:david_designers).update!(unread_at: 2.hours.ago)
    memberships(:david_watercooler).update!(unread_at: 2.hours.ago, involvement: :nothing)
    memberships(:david_david_and_jason).update!(unread_at: 1.hour.ago)
    rooms(:david_and_jason).messages.create! body: "Lunch?", client_message_id: "lunch", creator: users(:jason)

    digest = EmailDigest.new(users(:david), since: 1.day.ago)
    assert_equal rooms(:david_and_jason, :designers), digest.entries.map(&:room)
    assert_not_includes digest.entries.last.previews, messages(:second)
  end

  test "deliver all enqueues for people who are due" do
    travel_to Time.utc(2026, 12, 9, 9)
    users(:jason).update!(digested_at: 10.minutes.ago)
    users(:jz).update!(settings: { email_digests: false })

    EmailDigest.deliver_all

    delivered = enqueued_jobs.select { it["job_class"] == "EmailDigest::DeliverJob" }.map { GlobalID::Locator.locate(it["arguments"].first["_aj_globalid"]) }
    assert_equal users(:david, :kevin).sort, delivered.sort
  end
end
