require "test_helper"

class Message::AttachmentTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ActionDispatch::TestProcess

  test "creating a message creates image thumbnail" do
    message = create_attachment_message("moon.jpg", "image/jpeg")
    assert message.attachment.representation(:thumb).image.present?
  end

  test "creating a message creates video preview" do
    message = create_attachment_message("alpha-centuri.mov", "video/quicktime")
    assert message.reload.attachment.preview(format: :webp).image.attached?
  end

  test "an image is resized as it's read, instead of decoded whole first" do
    photo = file_fixture("black_hole.jpg").to_s
    blob = ActiveStorage::Blob.create_and_upload!(io: File.open(photo), filename: "black_hole.jpg")

    assert_same_pixels Vips::Image.thumbnail(photo, 480, height: 480, size: :down).write_to_buffer(".png"),
      blob.variant(resize_to_limit: [ 480, 480 ], format: :png).processed.download
  end

  test "the thumbnail of a photo taken with the phone upright is upright" do
    photo = Vips::Image.new_from_file(file_fixture("black_hole.jpg").to_s)
    sideways = photo.mutate { it.set_type! GObject::GINT_TYPE, "orientation", 6 }.write_to_buffer(".jpg")

    message = rooms(:hq).messages.create_with_attachment! creator: users(:david), client_message_id: "message",
      attachment: { io: StringIO.new(sideways), filename: "upright.jpg" }
    thumbnail = Vips::Image.new_from_buffer(message.attachment.representation(:thumb).processed.download, "")

    assert_equal [ 450, 800 ], [ thumbnail.width, thumbnail.height ]
  end

  test "the thumbnail of a TIFF is made from the image itself, not from a smaller copy inside" do
    scan = Vips::Image.new_from_file(file_fixture("black_hole.jpg").to_s).write_to_buffer(".tif", tile: true, pyramid: true)

    message = rooms(:hq).messages.create_with_attachment! creator: users(:david), client_message_id: "message",
      attachment: { io: StringIO.new(scan), filename: "scan.tif" }

    assert_same_pixels Vips::Image.new_from_buffer(scan, "").thumbnail_image(1200, height: 800, size: :down).write_to_buffer(".png"),
      message.attachment.representation(:thumb).processed.download
  end

  test "creating a blank message with attachment will use filename as plain text body" do
    message = create_attachment_message("moon.jpg", "image/jpeg")
    assert_equal message.plain_text_body, "moon.jpg"
  end

  test "an attachment over the size limit is refused, and one at it is kept" do
    with_max_attachment_size 10.kilobytes do
      error = assert_raises(ActiveRecord::RecordInvalid) { create_attachment_message("moon.jpg", "image/jpeg") }
      assert_equal "Attachment is larger than 10 KB", error.record.errors.full_messages.to_sentence
    end

    with_max_attachment_size file_fixture("moon.jpg").size do
      assert create_attachment_message("moon.jpg", "image/jpeg").persisted?
    end

    with_max_attachment_size 0 do
      assert create_attachment_message("moon.jpg", "image/jpeg").persisted?
    end
  end

  test "a message posted before the size limit was lowered can still be changed" do
    message = create_attachment_message("moon.jpg", "image/jpeg")

    with_max_attachment_size 10.kilobytes do
      assert message.update(body: "The moon")
    end
  end

  test "changing the file to one over the size limit is refused" do
    message = create_attachment_message("37s.png", "image/png")

    with_max_attachment_size 10.kilobytes do
      assert_raises(ActiveRecord::RecordInvalid) { message.update_with_attachment! attachment: fixture_file_upload("moon.jpg", "image/jpeg") }
    end

    assert_equal "37s.png", message.reload.attachment.filename.to_s
  end

  test "changing the file makes the thumbnail that the room shows, however the attributes are keyed" do
    message = create_attachment_message("37s.png", "image/png")
    message.update_with_attachment! "attachment" => fixture_file_upload("moon.jpg", "image/jpeg")

    assert message.reload.attachment.representation(:thumb).processed?
  end

  test "creating a message keeps an image that can't be decoded" do
    webp = Vips::Image.new_from_file(file_fixture("moon.jpg").to_s).webpsave_buffer
    message = create_unreadable_attachment_message(webp.byteslice(0, webp.bytesize / 2), "broken.webp")

    assert_equal "broken.webp", message.reload.attachment.filename.to_s
    assert_nil message.attachment.representation(:thumb).image
  end

  test "creating a message keeps a video that can't be decoded" do
    message = create_unreadable_attachment_message(file_fixture("alpha-centuri.mov").binread(64), "broken.mov")

    assert_equal "broken.mov", message.reload.attachment.filename.to_s
    assert_not message.attachment.preview(format: :webp).image.attached?
  end

  test "creating a message makes the video poster that the room shows" do
    message = create_attachment_message("alpha-centuri.mov", "video/quicktime")

    assert_no_difference -> { ActiveStorage::VariantRecord.count } do
      message.reload.attachment.preview(:poster).processed
    end
  end

  test "video previews are drawn by the previewer with a time limit, from a frame within the first 5 seconds" do
    assert_includes ActiveStorage.previewers, TimeLimitedVideoPreviewer
    assert_not_includes ActiveStorage.previewers, ActiveStorage::Previewer::VideoPreviewer
    assert_includes ActiveStorage.video_preview_arguments, "gte(t\\,5)"
  end

  test "creating a message gives up on a video preview that takes longer than the time limit" do
    started = nil
    message = nil

    with_ffmpeg_sleeping(5.seconds) do
      stub_const(TimeLimitedVideoPreviewer, :TIME_LIMIT, 0.2) do
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        message = create_attachment_message("alpha-centuri.mov", "video/quicktime")
      end
    end

    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
    assert_not message.reload.attachment.preview(format: :webp).image.attached?
  end

  test "creating a message makes no thumbnail of an image with more pixels than the limit" do
    moon = Vips::Image.new_from_file(file_fixture("moon.jpg").to_s)

    stub_const(PixelLimit, :MAX_PIXELS, moon.width * moon.height) do
      assert create_attachment_message("moon.jpg", "image/jpeg").attachment.representation(:thumb).processed?
    end

    stub_const(PixelLimit, :MAX_PIXELS, moon.width * moon.height - 1) do
      assert_not create_attachment_message("moon.jpg", "image/jpeg").attachment.representation(:thumb).processed?
    end
  end

  test "creating a message makes no preview of a video with more pixels than the limit" do
    stub_const(PixelLimit, :MAX_PIXELS, 1) do
      message = create_attachment_message("alpha-centuri.mov", "video/quicktime")
      assert_not message.reload.attachment.preview(format: :webp).image.attached?
    end
  end

  private
    def assert_same_pixels(expected, actual)
      expected, actual = [ expected, actual ].map { Vips::Image.new_from_buffer(it, "") }

      assert_equal [ expected.width, expected.height ], [ actual.width, actual.height ]
      assert_equal 0, (expected - actual).abs.max
    end

    def with_ffmpeg_sleeping(duration)
      Tempfile.create("ffmpeg") do |ffmpeg|
        ffmpeg.write "#!/bin/sh\n[ \"$1\" = \"-version\" ] && exit 0\nexec sleep #{duration.to_i}\n"
        ffmpeg.close
        File.chmod 0o755, ffmpeg.path

        previous, ActiveStorage.paths[:ffmpeg] = ActiveStorage.paths[:ffmpeg], ffmpeg.path
        yield
      ensure
        ActiveStorage.paths[:ffmpeg] = previous
      end
    end

    def create_attachment_message(file, content_type)
      rooms(:hq).messages.create_with_attachment! \
        creator: users(:david),
        client_message_id: "message",
        attachment: fixture_file_upload(file, content_type)
    end

    def create_unreadable_attachment_message(content, filename)
      rooms(:hq).messages.create_with_attachment! \
        creator: users(:david),
        client_message_id: "message",
        attachment: { io: StringIO.new(content), filename: filename }
    end
end
