require "test_helper"

class ImportTest < ActiveSupport::TestCase
  test "an import that fails unexpectedly is marked crashed, and can be tried again" do
    import = imports(:discord)
    import.update!(status: :pending)
    ActiveStorage::Blob.any_instance.stubs(:open).raises(Errno::ENOENT)

    assert_raises(Errno::ENOENT) { import.process }
    assert_equal "crashed", import.reload.failure

    assert_enqueued_with job: ImportJob, args: [ import ] do
      import.retry_later
    end
    assert import.reload.pending?
    assert_nil import.failure
  end

  test "an import waits while another one runs, and starts when that one's done" do
    stub_dns_resolution "93.184.216.34"
    stub_request(:get, %r{\Ahttps://cdn\.discordapp\.com/}).to_return(status: 404)

    running = Import.create!(creator: users(:david), status: :processing, export: { io: file_fixture("discord_export.zip").open, filename: "discord.zip" })
    waiting = imports(:discord)
    waiting.update!(status: :pending)

    assert_no_enqueued_jobs only: ImportJob do
      waiting.process
    end
    assert waiting.reload.pending?

    running.update!(status: :pending)
    assert_enqueued_with job: ImportJob, args: [ waiting ] do
      running.process
    end
    assert running.reload.completed?
  end

  test "a second job for an import that's already running does nothing" do
    import = imports(:discord)
    import.update!(status: :processing)

    import.process
    assert import.reload.processing?
  end

  test "an import left waiting with nothing running ahead of it counts as stalled" do
    import = imports(:discord)
    import.update!(status: :pending)

    travel Import::STALLED_AFTER + 1.minute do
      assert import.stopped?
    end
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
