require "test_helper"

class User::AvatarTest < ActiveSupport::TestCase
  test "avatar_variant is a resized variant of a variable avatar" do
    users(:kevin).avatar.attach io: file_fixture("moon.jpg").open, filename: "moon.jpg", content_type: "image/jpeg"

    assert_kind_of ActiveStorage::VariantWithRecord, users(:kevin).avatar_variant
  end

  test "avatar_variant is nil when the avatar cannot be resized" do
    users(:kevin).avatar.attach io: file_fixture("pixel.bmp").open, filename: "pixel.bmp", content_type: "image/bmp"

    assert_nil users(:kevin).avatar_variant
  end

  test "avatar_variant is nil without an avatar" do
    assert_nil users(:kevin).avatar_variant
  end

  test "an avatar with more pixels than the limit is rejected" do
    assert_not users(:kevin).update(avatar: { io: file_fixture("oversized.png").open, filename: "oversized.png", content_type: "image/png" })
    assert_equal [ "is too large or can't be read" ], users(:kevin).errors[:avatar]
  end

  test "an avatar uploaded before it's attached, with a size only its uploader gave, is rejected" do
    blob = ActiveStorage::Blob.create_and_upload! \
      io: file_fixture("moon.jpg").open, filename: "moon.jpg", content_type: "image/jpeg", metadata: { width: 1, height: 1 }

    assert_not users(:kevin).update(avatar: blob)
    assert_equal [ "is too large or can't be read" ], users(:kevin).errors[:avatar]
  end

  test "an avatar attached before the limit doesn't hold back other changes" do
    blob = ActiveStorage::Blob.create_and_upload! io: file_fixture("oversized.png").open, filename: "oversized.png", content_type: "image/png"
    ActiveStorage::Attachment.create! record: users(:kevin), name: "avatar", blob: blob

    assert users(:kevin).reload.update(name: "Kevin M")
  end
end
