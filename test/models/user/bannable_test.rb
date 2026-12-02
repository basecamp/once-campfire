require "test_helper"

class User::BannableTest < ActiveSupport::TestCase
  test "banned users are visible to administrators only" do
    users(:kevin).banned!

    assert_includes User.visible_to(users(:david)), users(:kevin)
    assert_not_includes User.visible_to(users(:jz)), users(:kevin)
  end

  test "banning bans the public addresses the user signed in from and skips the private ones" do
    user = users(:kevin)
    user.sessions.create!(ip_address: "203.0.113.1", user_agent: "Test")
    user.sessions.create!(ip_address: "::ffff:192.168.1.20", user_agent: "Test")

    user.ban

    assert user.reload.banned?
    assert_equal [ "203.0.113.1" ], user.bans.pluck(:ip_address)
  end

  test "banning someone who only signed in from private addresses bans them without banning an address" do
    user = users(:kevin)
    user.sessions.create!(ip_address: "192.168.1.20", user_agent: "Test")
    user.sessions.create!(ip_address: "127.0.0.1", user_agent: "Test")

    user.ban

    assert user.reload.banned?
    assert_empty user.bans
    assert_empty user.sessions
  end
end
