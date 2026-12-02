require "test_helper"

class RoomsHelperTest < ActionView::TestCase
  setup do
    Current.user = users(:david)
  end

  test "the composer invites a message to the room by name" do
    assert_equal "Message #Designers", composer_placeholder(rooms(:designers))
  end

  test "in a direct room it names the other people instead" do
    assert_equal "Message Jason", composer_placeholder(rooms(:david_and_jason))
  end
end
