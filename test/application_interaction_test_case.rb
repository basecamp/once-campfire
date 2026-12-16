require "test_helper"

class ApplicationInteractionTestCase < RailsJsdom::TestCase
  include SystemTestHelper
  include RichTextEditorHelper

  def wait_for_cable_connection
    assert_selector "turbo-cable-stream-source[connected]", count: 3, visible: false
  end

  def wait_for_sidebar_reload
    assert_selector "turbo-frame#user_sidebar[complete]", visible: false
  end

  def assert_room_read(room)
    assert_selector ".rooms a:not(.unread)", text: room.name
  end

  def assert_room_unread(room)
    assert_selector ".rooms a.unread", text: room.name
  end
end
