require "test_helper"

class Message::PlayableVideoTest < ActiveSupport::TestCase
  include ActionDispatch::TestProcess

  test "an HEVC video gets an H.264 copy in a job, which the room switches to, and keeps its original" do
    message = post_video("clip-hevc.mov", "video/quicktime")
    assert_enqueued_with job: Message::TranscodeVideoJob, args: [ message ], queue: "transcoding"

    broadcasts = capture_turbo_stream_broadcasts([ message.room, :messages ]) do
      perform_enqueued_jobs only: Message::TranscodeVideoJob
    end

    message.reload
    assert_equal "clip-hevc.mp4", message.playable_video.filename.to_s
    assert_equal "video/mp4", message.playable_video.content_type
    assert_equal "h264,video\naac,audio\n", message.playable_video.open { probe it.path }
    assert_equal "clip-hevc.mov", message.attachment.filename.to_s
    assert_equal message.playable_video.blob, message.video_source.blob

    assert_equal [ "replace" ], broadcasts.map { it["action"] }
    assert_includes broadcasts.first.to_html, Rails.application.routes.url_helpers.rails_blob_path(message.playable_video, only_path: true)
  end

  test "H.264 in another container is copied into an MP4 as it is" do
    message = post_video("alpha-centuri.mov", "video/quicktime")
    perform_enqueued_jobs only: Message::TranscodeVideoJob

    assert_equal "h264,video\n", message.reload.playable_video.open { probe it.path }
    assert_equal message.attachment.blob.open { video_checksum it.path }, message.playable_video.open { video_checksum it.path }
  end

  test "a video is transcoded with as many threads as ffmpeg is given" do
    threads, Rails.configuration.x.ffmpeg_threads = Rails.configuration.x.ffmpeg_threads, 3
    message = post_video("clip-hevc.mov", "video/quicktime")
    message.transcode_video

    # x264 leaves its settings in the video
    assert_match(/ threads=3 /, message.reload.playable_video.download)
  ensure
    Rails.configuration.x.ffmpeg_threads = threads
  end

  test "an H.264 MP4 plays as it is" do
    message = post_video("clip.mp4", "video/mp4")
    perform_enqueued_jobs only: Message::TranscodeVideoJob

    assert_not message.reload.playable_video.attached?
    assert_equal message.attachment.blob, message.video_source.blob
  end

  test "changing the video plays the new one" do
    message = post_video("clip-hevc.mov", "video/quicktime")
    perform_enqueued_jobs only: Message::TranscodeVideoJob
    assert message.reload.playable_video.attached?

    message.update_with_attachment! attachment: fixture_file_upload("clip.mp4", "video/mp4")
    perform_enqueued_jobs only: Message::TranscodeVideoJob

    assert_equal "clip.mp4", message.reload.video_source.filename.to_s
  end

  test "changing the video twice at once keeps the copy of the last one" do
    message = Message.find(post_video("clip-hevc.mov", "video/quicktime").id)
    changed_again = false

    change_again = ->(*) do
      unless changed_again
        changed_again = true
        Message.find(message.id).update_with_attachment! attachment: fixture_file_upload("alpha-centuri.mov", "video/quicktime")
        Message.find(message.id).transcode_video
      end
    end

    ActiveSupport::Notifications.subscribed(change_again, "transaction.active_record") do
      message.update_with_attachment! attachment: fixture_file_upload("moon.jpg", "image/jpeg")
    end

    assert changed_again
    assert_equal "alpha-centuri.mp4", message.reload.video_source.filename.to_s
  end

  test "a video ffmpeg can't read keeps only its original" do
    message = rooms(:hq).messages.create_with_attachment! creator: users(:david), client_message_id: "broken",
      attachment: { io: StringIO.new(file_fixture("alpha-centuri.mov").binread(64)), filename: "broken.mov" }
    assert_enqueued_with job: Message::TranscodeVideoJob, args: [ message ]

    assert_nothing_raised { perform_enqueued_jobs only: Message::TranscodeVideoJob }
    assert_not message.reload.playable_video.attached?
  end

  test "a video changed while its copy is made doesn't get the copy of the previous one" do
    message = post_video("alpha-centuri.mov", "video/quicktime")
    Message.find(message.id).update_with_attachment!(attachment: fixture_file_upload("clip.mp4", "video/mp4"))

    assert_no_difference -> { ActiveStorage::Blob.count } do
      message.transcode_video
    end
    assert_equal "clip.mp4", message.reload.video_source.filename.to_s
  end

  test "a message deleted while its copy is made gets no copy, and the copy is removed" do
    message = post_video("alpha-centuri.mov", "video/quicktime")
    Message.where(id: message.id).delete_all

    assert_no_difference -> { ActiveStorage::Attachment.where(name: "playable_video").count } do
      assert_no_difference -> { ActiveStorage::Blob.count } do
        message.transcode_video
      end
    end
  end

  test "a file that isn't a video isn't transcoded" do
    assert_no_enqueued_jobs only: Message::TranscodeVideoJob do
      post_video("moon.jpg", "image/jpeg")
    end
  end

  private
    def post_video(file, content_type)
      rooms(:hq).messages.create_with_attachment! creator: users(:david), client_message_id: file,
        attachment: fixture_file_upload(file, content_type)
    end

    def probe(path)
      IO.popen([ "ffprobe", "-v", "error", "-show_entries", "stream=codec_name,codec_type", "-of", "csv=p=0", path ], &:read)
    end

    def video_checksum(path)
      IO.popen([ "ffmpeg", "-v", "error", "-i", path, "-map", "0:v", "-c", "copy", "-f", "md5", "-" ], &:read)
    end
end
