require "application_system_test_case"

class SidebarReloadTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
  end

  test "joining waits for the sidebar refresh before unread notices" do
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
      document.addEventListener("turbo:frame-load", function holdSidebarReload({ target }) {
        if (target.id !== "user_sidebar") return
        document.removeEventListener("turbo:frame-load", holdSidebarReload)
        target.addEventListener("turbo:before-frame-render", event => {
          event.preventDefault()
          window.resumeSidebarRender = event.detail.resume
          target.setAttribute("data-system-test-render-held", "")
        }, { once: true })
      })
    JS

    error = assert_raises(Minitest::Assertion) do
      join_room rooms(:hq)
    end
    assert_includes error.message, "turbo-frame#user_sidebar[complete]"
    assert_selector "#user_sidebar[data-system-test-render-held]", visible: false

    page.execute_script "window.resumeSidebarRender()"
    wait_for_sidebar_reload
    wait_for_cable_connection
    broadcast_unread_notice rooms(:designers), to: users(:jz), at: Time.current
    assert_room_unread rooms(:designers)
  ensure
    begin
      page.execute_script "window.resumeSidebarRender?.()" if script
    ensure
      page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script.fetch("identifier")) if script
    end
  end

  private
    def broadcast_unread_notice(room, to:, at:)
      ActionCable.server.broadcast UnreadRoomsChannel.stream_name_for(to.id), { roomId: room.id, at: at.to_f }
    end
end
