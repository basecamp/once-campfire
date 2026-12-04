require "test_helper"

class ImportTest < ActiveSupport::TestCase
  test "an export over the size limit isn't accepted" do
    import = Import.new(creator: users(:david), export: { io: StringIO.new("{}"), filename: "export.json" })
    import.export.blob.byte_size = Import::MAX_EXPORT_SIZE + 1

    assert_not import.valid?
    assert import.errors.of_kind?(:export, :too_large)
  end

  test "an import that fails unexpectedly is marked crashed, and can be tried again" do
    import = imports(:discord)
    ActiveStorage::Blob.any_instance.stubs(:open).raises(Errno::ENOENT)

    assert_raises(Errno::ENOENT) { import.process }
    assert_equal "crashed", import.reload.failure

    assert_enqueued_with job: ImportJob, args: [ import ] do
      import.retry_later
    end
    assert import.reload.pending?
    assert_nil import.failure
  end

  test "an import that stops making progress counts as stalled" do
    import = imports(:discord)
    import.update!(status: :processing)
    assert_not import.stalled?

    travel Import::STALLED_AFTER + 1.minute do
      assert import.stalled?
      assert_equal "stalled", import.stopped_reason
      assert_not_includes Import.running, import
    end
  end
end
