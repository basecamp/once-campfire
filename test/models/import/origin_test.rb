require "test_helper"

class Import::OriginTest < ActiveSupport::TestCase
  test "find_or_create creates a record once and finds it after" do
    room = Import::Origin.find_or_create("slack/room/C01") { Rooms::Open.create!(name: "general", creator: users(:david)) }

    assert_equal room, Import::Origin.find_or_create("slack/room/C01") { flunk "created twice" }
  end

  test "a record that was deleted since is created again" do
    room = Import::Origin.find_or_create("slack/room/C01") { Rooms::Open.create!(name: "general", creator: users(:david)) }
    room.destroy!

    recreated = Import::Origin.find_or_create("slack/room/C01") { Rooms::Open.create!(name: "general", creator: users(:david)) }
    assert_not_equal room.id, recreated.id
    assert_equal recreated, Import::Origin.record_for("slack/room/C01")
  end
end
