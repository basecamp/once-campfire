module Message::Attachment
  extend ActiveSupport::Concern

  THUMBNAIL_MAX_WIDTH = 1200
  THUMBNAIL_MAX_HEIGHT = 800

  # Decoding a picture, or a video's frame, costs in proportion to its pixels, however small the file. The largest
  # phone photos have 200 million.
  THUMBNAIL_MAX_PIXELS = 250_000_000

  # Only a size the analyzer read counts. Without one, the analyzer couldn't read the file's header, and the previewer
  # wouldn't either; before analysis, the size is whatever the uploader said.
  def self.too_many_pixels_to_preview?(blob)
    if blob.image? || blob.video?
      width, height = blob.metadata.values_at(:width, :height)
      !blob.analyzed? || width.nil? || height.nil? || width * height > THUMBNAIL_MAX_PIXELS
    end
  end

  included do
    has_one_attached :attachment do |attachable|
      attachable.variant :thumb, resize_to_limit: [ THUMBNAIL_MAX_WIDTH, THUMBNAIL_MAX_HEIGHT ]
      attachable.variant :poster, format: :webp, resize_to_limit: [ THUMBNAIL_MAX_WIDTH, THUMBNAIL_MAX_HEIGHT ]
    end

    validate :attachment_within_size_limit, on: :create, if: :attachment?
  end

  module ClassMethods
    def create_with_attachment!(attributes)
      create!(attributes).tap(&:process_attachment)
    end

    def attachment_size_allowed?(byte_size)
      max_attachment_size.zero? || byte_size <= max_attachment_size
    end

    def max_attachment_size
      Rails.configuration.x.max_attachment_size
    end

    def human_max_attachment_size
      ActiveSupport::NumberHelper.number_to_human_size(max_attachment_size)
    end
  end

  def attachment?
    attachment.attached?
  end

  def process_attachment
    ensure_attachment_analyzed
    process_attachment_thumbnail
    transcode_video_later if attachment.video?
  end

  private
    def attachment_within_size_limit
      unless self.class.attachment_size_allowed?(attachment.byte_size)
        errors.add :attachment, "is larger than #{self.class.human_max_attachment_size}"
      end
    end

    def ensure_attachment_analyzed
      attachment&.analyze
    end

    # A file that ffmpeg or libvips can't decode is still the message: post it without a preview.
    def process_attachment_thumbnail
      return if Message::Attachment.too_many_pixels_to_preview?(attachment)

      case
      when attachment.video?
        attachment.preview(:poster).processed
      when attachment.representable?
        attachment.representation(:thumb).processed
      end
    rescue ActiveStorage::PreviewError, Vips::Error => error
      Rails.logger.warn "Posted #{attachment.filename} without a preview: #{error.class}: #{error.message.lines.first&.chomp}"
    end
end
