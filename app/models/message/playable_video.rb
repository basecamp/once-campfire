# Not every browser plays every video, an iPhone's HEVC .mov above all. A video that isn't H.264 with AAC audio in an
# MP4 gets a copy that is, made in a job after it's posted. The original stays the attachment, for downloads.
module Message::PlayableVideo
  extend ActiveSupport::Concern

  TRANSCODING_TIME_LIMIT = 15.minutes
  REMUX_OPTIONS = %w[ -c copy -movflags +faststart ].freeze
  TRANSCODE_OPTIONS = %w[
    -c:v libx264 -preset veryfast -crf 23 -pix_fmt yuv420p
    -vf scale=w='min(1920,iw)':h='min(1920,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2
    -c:a aac -b:a 128k -movflags +faststart
  ].freeze

  class TranscodingError < StandardError; end

  included do
    has_one_attached :playable_video
  end

  def transcode_video_later
    Message::TranscodeVideoJob.perform_later(self)
  end

  def transcode_video
    video = attachment.blob

    video.open do |original|
      if options = playable_video_options(probe_codecs(original.path))
        Tempfile.create([ "playable", ".mp4" ]) do |copy|
          run_ffmpeg original.path, copy.path, options
          attach_playable_video copy.path, video
        end
      end
    end
  rescue TranscodingError => error
    Rails.logger.warn "Kept #{attachment.filename} without a playable copy: #{error.message}"
  end

  def video_source
    if playable_video.attached?
      playable_video
    else
      attachment
    end
  end

  private
    def probe_codecs(path)
      output = IO.popen([ ffprobe, "-v", "error", "-show_entries", "stream=codec_type,codec_name", "-of", "csv=p=0", path ],
        in: IO::NULL, err: IO::NULL, &:read)

      output.lines.map { it.chomp.split(",") }.group_by(&:last).transform_values { |streams| streams.map(&:first) }
    end

    # Nothing to do without a video stream, or for an MP4 that already plays. H.264 and AAC in another container only
    # need copying into an MP4; anything else is encoded again.
    def playable_video_options(codecs)
      h264_and_aac = codecs["video"] == [ "h264" ] && codecs.fetch("audio", []).all?("aac")

      case
      when codecs["video"].blank? then nil
      when h264_and_aac && attachment.content_type == "video/mp4" then nil
      when h264_and_aac then REMUX_OPTIONS
      else TRANSCODE_OPTIONS
      end
    end

    def run_ffmpeg(input, output, options)
      threads = [ "-threads", Rails.configuration.x.ffmpeg_threads.to_s ]

      Tempfile.create("ffmpeg-errors") do |errors|
        pid = Process.spawn(ffmpeg, "-y", "-v", "error", *threads, "-i", input, *options, *threads, output, in: IO::NULL, out: IO::NULL, err: errors)
        Process.setpriority Process::PRIO_PROCESS, pid, 10

        begin
          Timeout.timeout(TRANSCODING_TIME_LIMIT) { Process.wait(pid) }
          pid = nil
        rescue Timeout::Error
          raise TranscodingError, "ffmpeg took longer than #{TRANSCODING_TIME_LIMIT.inspect}"
        ensure
          if pid
            Process.kill :KILL, pid
            Process.wait pid
          end
        end

        unless $?.success?
          raise TranscodingError, "ffmpeg failed (#{$?}): #{File.read(errors.path).lines.first&.chomp}"
        end
      end
    end

    # A message deleted, or given another file, while the copy was made gets no copy.
    def attach_playable_video(path, video)
      blob = File.open(path) do |file|
        ActiveStorage::Blob.create_and_upload! io: file, filename: "#{attachment.filename.base}.mp4", content_type: "video/mp4"
      end

      if with_lock { attachment.blob == video && playable_video.attach(blob) }
        broadcast_replace_to room, :messages, target: [ self, :presentation ], partial: "messages/presentation",
          attributes: { maintain_scroll: true }
      else
        blob.purge
      end
    rescue ActiveRecord::RecordNotFound
      blob.purge
    end

    def ffmpeg
      ActiveStorage.paths[:ffmpeg] || "ffmpeg"
    end

    def ffprobe
      ActiveStorage.paths[:ffprobe] || "ffprobe"
    end
end
