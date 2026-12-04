require "test_helper"

class ImportTest < ActiveSupport::TestCase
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

  test "an import waits while another one runs" do
    stub_dns_resolution "93.184.216.34"
    stub_request(:get, %r{\Ahttps://cdn\.discordapp\.com/}).to_return(status: 404)
    running = Import.create!(creator: users(:david), status: :processing, export: { io: file_fixture("discord_export.zip").open, filename: "discord.zip" })
    waiting = imports(:discord)
    waiting.update!(status: :pending)

    assert_enqueued_with job: ImportJob, args: [ waiting ] do
      waiting.process
    end
    assert waiting.reload.pending?

    running.update!(status: :completed)
    waiting.process
    assert waiting.reload.completed?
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
