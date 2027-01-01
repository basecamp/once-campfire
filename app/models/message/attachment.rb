module Message::Attachment
  extend ActiveSupport::Concern

  THUMBNAIL_MAX_WIDTH = 1200
  THUMBNAIL_MAX_HEIGHT = 800

  included do
    has_one_attached :attachment do |attachable|
      attachable.variant :thumb, resize_to_limit: [ THUMBNAIL_MAX_WIDTH, THUMBNAIL_MAX_HEIGHT ]
      attachable.variant :poster, format: :webp, resize_to_limit: [ THUMBNAIL_MAX_WIDTH, THUMBNAIL_MAX_HEIGHT ]
    end

    validate :attachment_within_size_limit, if: -> { attachment? && attachment_changes.key?("attachment") }
  end

  module ClassMethods
    def create_with_attachment!(attributes)
      create!(attributes).tap { |message| message.process_attachment if attachment_in?(attributes) }
    end

    def attachment_in?(attributes)
      attributes[:attachment].present? || attributes["attachment"].present?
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

  # A playable copy is of the video the message had before, so it goes too, before the new one can get its own
  def update_with_attachment!(attributes)
    has_attachment = self.class.attachment_in?(attributes)

    transaction do
      update!(attributes)
      playable_video.purge_later if has_attachment
    end

    process_attachment if has_attachment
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
      return if PixelLimit.exceeded_by?(attachment)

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
