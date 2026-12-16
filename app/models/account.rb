class Account < ApplicationRecord
  include Joinable

  has_one_attached :logo, analyze: :immediately do |attachable|
    attachable.variant :large, resize_to_limit: [ 512, 512 ], format: :png
    attachable.variant :small, resize_to_limit: [ 192, 192 ], format: :png
  end

  validates :logo, pixel_limit: true

  has_json :settings, restrict_room_creation_to_administrators: false, restrict_custom_emoji_to_administrators: false, voice_notes_enabled: true,
    verify_email_addresses: false, email_notifications: true, email_digests: true

  def custom_emoji_addable_by?(user)
    user.administrator? || !settings.restrict_custom_emoji_to_administrators?
  end

  # Only while email is on, since without it nobody could finish signing up
  def verifies_email_addresses?
    settings.verify_email_addresses? && ApplicationMailer.perform_deliveries
  end

  def sends_email_notifications?
    settings.email_notifications? && ApplicationMailer.perform_deliveries
  end

  def sends_email_digests?
    settings.email_digests? && ApplicationMailer.perform_deliveries
  end

  def logo_variant(size)
    logo.variant(size).processed if logo.variable?
  end
end
