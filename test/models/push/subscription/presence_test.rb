require "test_helper"

class Push::Subscription::PresenceTest < ActiveSupport::TestCase
  setup do
    @laptop, @room = push_subscriptions(:david_chrome), rooms(:designers)
  end

  test "a device stays present until every page showing the room has gone" do
    2.times { Push::Subscription::Presence.present @laptop, @room }

    Push::Subscription::Presence.absent @laptop, @room
    assert present?

    Push::Subscription::Presence.absent @laptop, @room
    assert_not present?
    assert_not Push::Subscription::Presence.exists?
  end

  # A page that leaves a room as it opens it again, like a Turbo visit to the same room, can be heard from in either
  # order.
  test "a page that goes and comes back leaves the device present whichever is heard first" do
    Push::Subscription::Presence.present @laptop, @room
    Push::Subscription::Presence.absent @laptop, @room
    Push::Subscription::Presence.present @laptop, @room
    assert present?

    Push::Subscription::Presence.present @laptop, @room
    Push::Subscription::Presence.absent @laptop, @room
    assert present?
  end

  test "a device counts as present only until the connection TTL passes" do
    Push::Subscription::Presence.present @laptop, @room

    travel Membership::Connectable::CONNECTION_TTL + 1.second
    assert_not present?
  end

  test "a device whose presence lapsed counts its pages from one again" do
    2.times { Push::Subscription::Presence.present @laptop, @room }
    travel Membership::Connectable::CONNECTION_TTL + 1.second

    Push::Subscription::Presence.present @laptop, @room
    Push::Subscription::Presence.absent @laptop, @room
    assert_not present?
  end

  test "refreshing keeps the device present without counting another page" do
    Push::Subscription::Presence.present @laptop, @room
    travel 50.seconds
    Push::Subscription::Presence.refresh @laptop, @room
    travel 50.seconds
    assert present?

    Push::Subscription::Presence.absent @laptop, @room
    assert_not present?
  end

  test "refreshing marks a device present again once its presence lapsed or went" do
    Push::Subscription::Presence.refresh @laptop, @room
    assert present?

    travel Membership::Connectable::CONNECTION_TTL + 1.second
    Push::Subscription::Presence.refresh @laptop, @room
    assert_equal 1, Push::Subscription::Presence.sole.connections
  end

  # Removing a user, changing a password and an expired endpoint all remove subscriptions with delete_all, which skips
  # callbacks, so the database removes their presences.
  test "removing a subscription or a room removes its presences" do
    empty_room = Rooms::Closed.create!(name: "Empty", creator: users(:david))
    Push::Subscription::Presence.present @laptop, @room
    Push::Subscription::Presence.present push_subscriptions(:jason_chrome), @room
    Push::Subscription::Presence.present push_subscriptions(:jason_chrome), empty_room

    Push::Subscription.where(id: @laptop).delete_all
    assert_equal 2, Push::Subscription::Presence.count

    Room.where(id: empty_room).delete_all
    assert_equal [ @room ], Push::Subscription::Presence.all.map(&:room)
  end

  private
    def present?
      Push::Subscription::Presence.current.exists?(push_subscription: @laptop, room: @room)
    end
end
