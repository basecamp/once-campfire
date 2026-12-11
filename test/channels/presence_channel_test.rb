require "test_helper"

class PresenceChannelTest < ActionCable::Channel::TestCase
  setup do
    stub_connection(current_user: users(:david))
  end

  test "subscribes" do
    room = users(:david).rooms.first

    subscribe room_id: room.id

    assert subscription.confirmed?
    assert_has_stream_for room
  end

  test "rejects subscription to a room that the user is not a member of" do
    subscribe room_id: Rooms::Closed.create!(name: "New Room", creator: users(:david)).id

    assert subscription.rejected?
  end

  test "rejects subscription to non-existent room" do
    subscribe room_id: -1

    assert subscription.rejected?
  end

  test "rejects subscription without a room" do
    subscribe room_id: -1

    assert subscription.rejected?
  end

  test "subscribing marks the membership as connected" do
    membership = users(:david).memberships.first

    assert_changes -> { membership.reload.connected? }, from: false, to: true do
      subscribe room_id: membership.room_id
    end
  end

  test "subscribing tells the user's other tabs when they read the room" do
    membership = users(:david).memberships.first

    freeze_time do
      assert_broadcast_on "user_#{users(:david).id}_reads", { room_id: membership.room_id, at: Time.current.to_f } do
        subscribe room_id: membership.room_id
      end
    end
  end

  test "unsubscribing marks the membership as disconnected" do
    membership = users(:david).memberships.first
    subscribe room_id: membership.room_id

    assert_changes -> { membership.reload.connected? }, from: true, to: false do
      unsubscribe
    end
  end

  test "refreshing keeps the membership connected" do
    membership = users(:david).memberships.first
    subscribe room_id: membership.room_id

    travel 50.seconds
    perform :refresh
    travel 50.seconds

    assert membership.reload.connected?
  end

  test "subscribing with this browser's push endpoint marks the device present in the room" do
    membership = users(:david).memberships.first

    subscribe room_id: membership.room_id, push_endpoint: push_subscriptions(:david_chrome).endpoint

    assert device_present?(push_subscriptions(:david_chrome), membership.room)
  end

  test "subscribing without a push endpoint marks no device present" do
    assert_no_difference -> { Push::Subscription::Presence.count } do
      subscribe room_id: users(:david).memberships.first.room_id
    end
  end

  test "another user's push endpoint marks no device present" do
    assert_no_difference -> { Push::Subscription::Presence.count } do
      subscribe room_id: users(:david).memberships.first.room_id, push_endpoint: push_subscriptions(:jason_chrome).endpoint
    end
  end

  test "going absent or unsubscribing stops the device being present" do
    membership = users(:david).memberships.first
    subscribe room_id: membership.room_id, push_endpoint: push_subscriptions(:david_chrome).endpoint

    perform :absent
    assert_not device_present?(push_subscriptions(:david_chrome), membership.room)

    perform :present
    assert device_present?(push_subscriptions(:david_chrome), membership.room)

    unsubscribe
    assert_not device_present?(push_subscriptions(:david_chrome), membership.room)
  end

  test "a page counts once on its device, however often it says it's absent" do
    membership = users(:david).memberships.first
    Push::Subscription::Presence.present push_subscriptions(:david_chrome), membership.room # Another tab on the device

    subscribe room_id: membership.room_id, push_endpoint: push_subscriptions(:david_chrome).endpoint
    perform :absent
    unsubscribe

    assert device_present?(push_subscriptions(:david_chrome), membership.room)
  end

  test "refreshing keeps the device present" do
    membership = users(:david).memberships.first
    subscribe room_id: membership.room_id, push_endpoint: push_subscriptions(:david_chrome).endpoint

    travel 50.seconds
    perform :refresh
    travel 50.seconds

    assert device_present?(push_subscriptions(:david_chrome), membership.room)
  end

  test "unsubscribing once the membership is gone still stops the streams" do
    membership = users(:david).memberships.first
    subscribe room_id: membership.room_id
    membership.destroy

    unsubscribe

    assert_no_streams
  end

  test "being present or refreshing once the membership is gone does nothing" do
    membership = users(:david).memberships.first
    subscribe room_id: membership.room_id
    membership.destroy

    assert_no_difference -> { Membership.count } do
      perform :present
      perform :refresh
    end
  end

  private
    def device_present?(subscription, room)
      Push::Subscription::Presence.current.exists?(push_subscription: subscription, room: room)
    end
end
