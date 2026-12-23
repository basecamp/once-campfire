require "test_helper"

class AccountTest < ActiveSupport::TestCase
  test "settings" do
    accounts(:signal).settings.restrict_room_creation_to_administrators = true
    assert accounts(:signal).settings.restrict_room_creation_to_administrators?
    assert_equal({ "restrict_room_creation_to_administrators" => true, "restrict_custom_emoji_to_administrators" => false, "voice_notes_enabled" => true, "verify_email_addresses" => false, "email_notifications" => true, "email_digests" => true }, accounts(:signal)[:settings])

    accounts(:signal).update!(settings: { "restrict_room_creation_to_administrators" => "true" })
    assert accounts(:signal).reload.settings.restrict_room_creation_to_administrators?

    accounts(:signal).settings.restrict_room_creation_to_administrators = false
    assert_not accounts(:signal).settings.restrict_room_creation_to_administrators?
    assert_equal({ "restrict_room_creation_to_administrators" => false, "restrict_custom_emoji_to_administrators" => false, "voice_notes_enabled" => true, "verify_email_addresses" => false, "email_notifications" => true, "email_digests" => true }, accounts(:signal)[:settings])
    accounts(:signal).update!(settings: { "restrict_room_creation_to_administrators" => "false" })
    assert_not accounts(:signal).reload.settings.restrict_room_creation_to_administrators?
  end

  test "voice notes are enabled until turned off" do
    assert accounts(:signal).settings.voice_notes_enabled?

    accounts(:signal).update!(settings: { "voice_notes_enabled" => "false" })
    assert_not accounts(:signal).reload.settings.voice_notes_enabled?
  end

  test "email addresses are verified only when turned on and email is on" do
    assert_not accounts(:signal).verifies_email_addresses?

    accounts(:signal).update!(settings: { "verify_email_addresses" => "true" })
    assert accounts(:signal).verifies_email_addresses?

    ActionMailer::Base.perform_deliveries = false
    assert_not accounts(:signal).verifies_email_addresses?
  ensure
    ActionMailer::Base.perform_deliveries = true
  end

  test "logo_variant is a resized variant of a variable logo" do
    accounts(:signal).logo.attach io: file_fixture("moon.jpg").open, filename: "moon.jpg", content_type: "image/jpeg"

    assert_kind_of ActiveStorage::VariantWithRecord, accounts(:signal).logo_variant(:large)
  end

  test "logo_variant is nil when the logo cannot be resized" do
    accounts(:signal).logo.attach io: file_fixture("pixel.bmp").open, filename: "pixel.bmp", content_type: "image/bmp"

    assert_nil accounts(:signal).logo_variant(:large)
  end

  test "logo_variant is nil without a logo" do
    assert_nil accounts(:signal).logo_variant(:large)
  end

  test "a logo with more pixels than the limit is rejected" do
    assert_not accounts(:signal).update(logo: { io: file_fixture("oversized.png").open, filename: "oversized.png", content_type: "image/png" })
    assert_equal [ "is too large or can't be read" ], accounts(:signal).errors[:logo]
  end
end
