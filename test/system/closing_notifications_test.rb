require "application_system_test_case"

class ClosingNotificationsTest < ApplicationSystemTestCase
  setup do
    sign_in "kevin@37signals.com"
    show_notifications_for rooms(:designers), rooms(:david_and_kevin)
  end

  teardown do
    page.driver.browser.execute_cdp "Page.removeScriptToEvaluateOnNewDocument", identifier: @notifications_script if @notifications_script
    page.execute_script("localStorage.clear()") if page.current_url.start_with?("http")
  end

  test "opening a room closes its notifications" do
    join_room rooms(:designers)

    assert_notifications_closed_for rooms(:designers)
    assert_not_includes closed_notification_room_ids, rooms(:david_and_kevin).id
  end

  test "reading a room somewhere else closes its notifications here" do
    join_room rooms(:hq)
    assert_empty closed_notification_room_ids

    ActionCable.server.broadcast "user_#{users(:kevin).id}_reads", { room_id: rooms(:designers).id, at: Time.current.to_f }

    assert_notifications_closed_for rooms(:designers)
    assert_not_includes closed_notification_room_ids, rooms(:david_and_kevin).id
  end

  private
    # Headless Chrome has no push service, so stand in for the notifications the service worker would have shown. Pages
    # loaded after signing in get them, so the room signing in lands on doesn't close any. A closed notification stays
    # closed on the next page. The browser is shared with other system tests, so teardown removes this again.
    def show_notifications_for(*rooms)
      @notifications_script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
        (() => {
          const closedRoomIds = () => JSON.parse(localStorage.getItem("closed-notifications-for-test") || "[]")
          const notificationFor = roomId => ({
            data: { path: `/rooms/${roomId}`, badge: 1, room_id: roomId },
            close: () => localStorage.setItem("closed-notifications-for-test", JSON.stringify([ ...closedRoomIds(), roomId ]))
          })
          const registration = {
            getNotifications: async () => #{rooms.map(&:id).to_json}.filter(roomId => !closedRoomIds().includes(roomId)).map(notificationFor),
            pushManager: { getSubscription: async () => null }
          }
          navigator.serviceWorker.getRegistration = async () => registration
        })()
      JS
    end

    def assert_notifications_closed_for(room)
      page.document.synchronize do
        unless closed_notification_room_ids.include?(room.id)
          raise Capybara::ExpectationNotMet, "Expected the notifications for room #{room.id} to be closed"
        end
      end
    end

    def closed_notification_room_ids
      page.evaluate_script(%(JSON.parse(localStorage.getItem("closed-notifications-for-test") || "[]")))
    end
end
