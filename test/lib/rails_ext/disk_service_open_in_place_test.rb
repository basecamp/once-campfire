require "test_helper"

class DiskServiceOpenInPlaceTest < ActiveSupport::TestCase
  setup do
    uploaded = ActiveStorage::Blob.create_and_upload!(io: file_fixture("moon.jpg").open, filename: "moon.jpg")
    @blob = ActiveStorage::Blob.find(uploaded.id)
  end

  test "a stored file is read where it is instead of from a copy" do
    @blob.open do |file|
      assert_equal @blob.service.path_for(@blob.key), file.path
      assert_equal file_fixture("moon.jpg").binread, file.read
    end

    assert @blob.service.exist?(@blob.key)
  end

  test "a file uploaded again leaves the one being read as it was" do
    @blob.open do |file|
      @blob.service.upload @blob.key, StringIO.new("another")
      assert_equal file_fixture("moon.jpg").binread, file.read
    end

    assert_equal "another", @blob.download
  end

  test "a file uploaded again that fails its check leaves the stored one alone" do
    assert_raises(ActiveStorage::IntegrityError) do
      @blob.service.upload @blob.key, StringIO.new("damaged"), checksum: @blob.checksum
    end

    path = @blob.service.path_for(@blob.key)
    assert_equal file_fixture("moon.jpg").binread, @blob.download
    assert_equal [ path ], Dir["#{path}*"]
  end

  test "an upload that's cut short leaves nothing behind" do
    key = ActiveStorage::Blob.generate_unique_secure_token
    io = StringIO.new("half").tap { it.stubs(:readpartial).raises(IOError) }

    assert_raises(IOError) { @blob.service.upload key, io }
    assert_empty Dir["#{@blob.service.path_for(key)}*"]
  end

  test "a file that's deleted while it's uploaded stays deleted" do
    service, key = @blob.service, @blob.key
    io = StringIO.new("late")
    io.define_singleton_method(:readpartial) { |*args| service.delete(key); super(*args) }

    assert_raises(Errno::ENOENT) { service.upload key, io }
    assert_empty Dir["#{service.path_for(key)}*"]
  end

  test "without a block, the caller gets a copy to delete" do
    copy = @blob.open

    assert_not_equal @blob.service.path_for(@blob.key), copy.path
    assert_equal file_fixture("moon.jpg").binread, copy.read
  ensure
    copy&.close!
  end

  test "opening a file that is gone" do
    @blob.service.delete @blob.key

    assert_raises(ActiveStorage::FileNotFoundError) { @blob.open { flunk } }
  end
end
