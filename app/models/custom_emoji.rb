class CustomEmoji < ApplicationRecord
  include ActionText::Attachable

  CONTENT_TYPE = "application/vnd.campfire.custom-emoji"
  IMAGE_TYPES = %w[ image/png image/gif image/jpeg image/webp ]
  STILL_IMAGE_TYPES = %w[ image/png image/jpeg ]
  MAX_IMAGE_SIZE = 128.kilobytes
  MAX_NAME_LENGTH = 14 # Fits a boost with its colons

  belongs_to :creator, class_name: "User", default: -> { Current.user }, optional: true
  has_one_attached :image, analyze: :immediately do |attachable|
    attachable.variant :small, resize_to_limit: [ 128, 128 ], process: :immediately
  end

  normalizes :name, with: -> { it.strip.downcase.delete(":") }

  validates :name, presence: true, uniqueness: true, length: { maximum: MAX_NAME_LENGTH },
    format: { with: /\A[a-z0-9_+-]+\z/, message: "can only have letters, numbers, - + and _" }
  validate :image_is_a_small_picture
  validates :image, pixel_limit: true

  scope :ordered, -> { order(:name) }
  scope :filtered_by, ->(query) {
    name = sanitize_sql_like(query.downcase)
    where("name like ? escape '\\'", "%#{name}%").order(Arel.sql(sanitize_sql_array([ "name like ? escape '\\' desc", "#{name}%" ])))
  }

  def self.version
    pick(Arel.sql("count(*)"), Arel.sql("max(id)"), Arel.sql("max(updated_at)")).join("-")
  end

  def shortcode
    ":#{name}:"
  end

  def attachable_content_type
    CONTENT_TYPE
  end

  def to_attachable_partial_path
    "custom_emojis/attachment"
  end

  def to_editor_content_attachment_partial_path
    "custom_emojis/attachment"
  end

  def attachable_plain_text_representation(caption)
    shortcode
  end

  # Resizing an animated image keeps only its first frame, so GIFs and WebPs are shown as they were uploaded
  def displayed_image
    if image.content_type.in?(STILL_IMAGE_TYPES)
      image.variant(:small)
    else
      image
    end
  end

  private
    def image_is_a_small_picture
      if !image.attached?
        errors.add :image, :blank
      elsif IMAGE_TYPES.exclude?(image.content_type)
        errors.add :image, :wrong_type, message: "must be a PNG, GIF, JPEG or WebP"
      elsif image.byte_size > MAX_IMAGE_SIZE
        errors.add :image, :too_large, message: "must be smaller than 128 KB"
      end
    end
end
