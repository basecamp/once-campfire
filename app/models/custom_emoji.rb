class CustomEmoji < ApplicationRecord
  IMAGE_TYPES = %w[ image/png image/gif image/jpeg image/webp ]
  MAX_IMAGE_SIZE = 256.kilobytes

  belongs_to :creator, class_name: "User", default: -> { Current.user }, optional: true
  has_one_attached :image

  normalizes :name, with: -> { it.strip.downcase.delete(":") }

  validates :name, presence: true, uniqueness: true, length: { maximum: 32 },
    format: { with: /\A[a-z0-9_+-]+\z/, message: "can only have letters, numbers, - + and _" }
  validate :image_is_a_small_picture

  scope :ordered, -> { order(:name) }
  scope :filtered_by, ->(query) {
    name = sanitize_sql_like(query.downcase)
    where("name like ? escape '\\'", "%#{name}%").order(Arel.sql(sanitize_sql_array([ "name like ? escape '\\' desc", "#{name}%" ])))
  }

  def self.version
    Digest::SHA256.hexdigest(pluck(:id, :name, :updated_at).to_json)
  end

  def shortcode
    ":#{name}:"
  end

  private
    def image_is_a_small_picture
      if !image.attached?
        errors.add :image, "is missing"
      elsif IMAGE_TYPES.exclude?(image.content_type)
        errors.add :image, "must be a PNG, GIF, JPEG or WebP"
      elsif image.byte_size > MAX_IMAGE_SIZE
        errors.add :image, "must be smaller than 256 KB"
      end
    end
end
