require "test_helper"

class ByteSizeTest < ActiveSupport::TestCase
  test "reads bytes, and sizes with a unit in any case" do
    assert_equal 1048576, ByteSize.parse("1048576")
    assert_equal 2048, ByteSize.parse("2048b")
    assert_equal 314.kilobytes, ByteSize.parse("314kb")
    assert_equal 25.megabytes, ByteSize.parse("25MB")
    assert_equal 1.gigabyte, ByteSize.parse("1GB")
    assert_equal 1.5.gigabytes.floor, ByteSize.parse(" 1.5 Gb ")
    assert_equal 0, ByteSize.parse("0")
  end

  test "reads nothing from a value that isn't a size" do
    assert_nil ByteSize.parse(nil)
    assert_nil ByteSize.parse("")
    assert_nil ByteSize.parse("25 megabytes")
    assert_nil ByteSize.parse("-5MB")
    assert_nil ByteSize.parse("MB")
    assert_nil ByteSize.parse("0.5")
  end
end
