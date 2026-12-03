require "test_helper"

class BanTest < ActiveSupport::TestCase
  test "only public addresses can be banned" do
    assert Ban.public_address?("203.0.113.1")
    assert Ban.public_address?("2001:db8::1")

    assert_not Ban.public_address?("192.168.1.20")
    assert_not Ban.public_address?("10.0.0.1")
    assert_not Ban.public_address?("127.0.0.1")
    assert_not Ban.public_address?("::1")
    assert_not Ban.public_address?("169.254.1.1")
    assert_not Ban.public_address?("::ffff:192.168.1.20")
    assert_not Ban.public_address?("fd12::1")
    assert_not Ban.public_address?("fe80::1")

    assert_raises(IPAddr::InvalidAddressError) { Ban.public_address?("not an address") }
  end

  test "a ban refuses private and invalid addresses" do
    assert Ban.new(user: users(:kevin), ip_address: "203.0.113.1").valid?

    ban = Ban.new(user: users(:kevin), ip_address: "192.168.1.20")
    assert_not ban.valid?
    assert_equal [ "Ip address cannot be a private or internal IP address" ], ban.errors.full_messages

    ban = Ban.new(user: users(:kevin), ip_address: "not an address")
    assert_not ban.valid?
    assert_equal [ "Ip address is not a valid IP address" ], ban.errors.full_messages
  end
end
