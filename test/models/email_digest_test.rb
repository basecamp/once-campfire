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

  test "deliver all enqueues only people whose next digest is due" do
    travel_to Time.utc(2026, 12, 9, 9)
    users(:jason).update!(next_digest_at: 1.hour.from_now)
    users(:jz).update!(settings: { email_digests: "never" })

    EmailDigest.deliver_all

    delivered = enqueued_jobs.select { it["job_class"] == "EmailDigest::DeliverJob" }.map { GlobalID::Locator.locate(it["arguments"].first["_aj_globalid"]) }
    assert_equal users(:david, :kevin).sort, delivered.sort
    assert_enqueued_jobs 2, only: EmailDigest::DeliverJob, queue: "email"
  end

  test "mentions are kept in a room's preview and rank the room ahead of busier ones" do
    user = users(:kevin)
    room_with_mention = rooms(:hq)
    busier_room = rooms(:designers)

    mention = room_with_mention.messages.create!(body: "Hey #{mention_attachment_for(:kevin)}", client_message_id: "m1", creator: users(:david), created_at: 40.minutes.ago)
    later_1 = room_with_mention.messages.create!(body: "Later 1", client_message_id: "m2", creator: users(:david), created_at: 30.minutes.ago)
    later_2 = room_with_mention.messages.create!(body: "Later 2", client_message_id: "m3", creator: users(:david), created_at: 20.minutes.ago)
    later_3 = room_with_mention.messages.create!(body: "Later 3", client_message_id: "m4", creator: users(:david), created_at: 10.minutes.ago)

    5.times do |i|
      busier_room.messages.create!(body: "Noise #{i}", client_message_id: "noise-#{i}", creator: users(:david), created_at: (5 - i).minutes.ago)
    end

    memberships(:kevin_hq).update!(unread_at: 1.hour.ago, involvement: :mentions)
    memberships(:kevin_designers).update!(unread_at: 1.hour.ago, involvement: :mentions)

    digest = EmailDigest.new(user, since: 1.day.ago)
    assert_equal [ room_with_mention, busier_room ], digest.entries.map(&:room)
    assert_equal [ mention, later_2, later_3 ], digest.entries.first.previews
    assert_equal 1, digest.entries.first.more_count
    assert_not_includes digest.entries.first.previews, later_1
  end

  test "caps the number of rooms rendered while counting all unread rooms and messages" do
    user = users(:kevin)
    12.times do |i|
      room = Rooms::Open.create!(name: "Room #{i}", creator: users(:david))
      room.memberships.grant_to([ users(:david), user ])
      room.messages.create!(body: "Hello #{i}", client_message_id: "cap-#{i}", creator: users(:david), created_at: 10.minutes.ago)
      room.memberships.find_by!(user: user).update!(unread_at: 1.hour.ago)
    end

    digest = EmailDigest.new(user, since: 1.day.ago)
    assert_equal EmailDigest::MAX_ROOMS, digest.entries.size
    assert_equal 12, digest.rooms_count
    assert_equal 2, digest.more_rooms_count
    assert_equal 12, digest.messages_count
  end
end
