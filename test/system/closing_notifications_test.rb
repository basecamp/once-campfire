require "application_system_test_case"

class ClosingNotificationsTest < ApplicationSystemTestCase
  setup do
    sign_in "kevin@37signals.com"
    join_room rooms(:hq)

    @posted_at = Time.current
    show_notifications_for rooms(:designers), rooms(:david_and_kevin), posted_at: @posted_at
  end

  test "opening a room closes its notifications" do
    find("##{dom_id(rooms(:designers), :list)}").click

    assert_closed_notifications_for rooms(:designers)
  end

  test "reading a room somewhere else closes its notifications here" do
    broadcast_read rooms(:designers), at: Time.current

    assert_closed_notifications_for rooms(:designers)
  end

  test "a read from somewhere else keeps notifications for messages posted after it" do
    broadcast_read rooms(:designers), at: @posted_at - 1
    broadcast_read rooms(:david_and_kevin), at: Time.current

    assert_closed_notifications_for rooms(:david_and_kevin)
  end

  private
    def show_notifications_for(*rooms, posted_at:)
      page.execute_script <<~JS
        window.closedNotificationRoomIds = []
        const notifications = #{rooms.map(&:id).to_json}.map(roomId => ({
          data: { room_id: roomId, at: #{posted_at.to_f} },
          close: () => window.closedNotificationRoomIds.push(roomId)
        }))
        navigator.serviceWorker.getRegistration = async () => ({ getNotifications: async () => notifications })
      JS
    end

    def broadcast_read(room, at:)
      ActionCable.server.broadcast "user_#{users(:kevin).id}_reads", { room_id: room.id, at: at.to_f }
    end

    def assert_closed_notifications_for(room)
      page.document.synchronize do
        closed_room_ids = page.evaluate_script("window.closedNotificationRoomIds").uniq
        raise Capybara::ExpectationNotMet, "Closed notifications for rooms #{closed_room_ids}" unless closed_room_ids == [ room.id ]
      end
    end
end
