require "test_helper"

class CustomEmojiTest < ActiveSupport::TestCase
  test "a name is stored lowercase, without colons or spaces around it" do
    custom_emoji = CustomEmoji.create!(name: " :Thumbs_Up: ", image: image, creator: users(:kevin))

    assert_equal "thumbs_up", custom_emoji.name
    assert_equal ":thumbs_up:", custom_emoji.shortcode
  end

  test "a name has only letters, numbers, - + and _, and is not taken" do
    assert_not CustomEmoji.new(name: "two words", image: image).valid?
    assert_not CustomEmoji.new(name: "campfire", image: image).valid?
    assert_not CustomEmoji.new(name: "x" * 15, image: image).valid?
    assert CustomEmoji.new(name: "+1_-ok", image: image).valid?
    assert CustomEmoji.new(name: "x" * 14, image: image).valid?
  end

  test "the image is a small PNG, GIF, JPEG or WebP" do
    assert_not CustomEmoji.new(name: "missing").valid?

    svg = CustomEmoji.new(name: "drawing", image: { io: StringIO.new("<svg/>"), filename: "drawing.svg", content_type: "image/svg+xml" })
    assert_includes svg.tap(&:validate).errors[:image], "must be a PNG, GIF, JPEG or WebP"

    large = CustomEmoji.new(name: "large", image: { io: StringIO.new("x" * (CustomEmoji::MAX_IMAGE_SIZE + 1)), filename: "large.png", content_type: "image/png" })
    assert_includes large.tap(&:validate).errors[:image], "must be smaller than 128 KB"

    oversized = CustomEmoji.new(name: "oversized", image: { io: file_fixture("oversized.png").open, filename: "oversized.png", content_type: "image/png" })
    assert_includes oversized.tap(&:validate).errors[:image], "is too large or can't be read"
  end

  test "a still image is shown at 128 pixels, an animated one as it was uploaded" do
    moon = CustomEmoji.create!(name: "moon", image: { io: file_fixture("moon.jpg").open, filename: "moon.jpg", content_type: "image/jpeg" })

    assert moon.displayed_image.processed?
    moon.displayed_image.image.blob.analyze
    assert_equal [ 128, 128 ], moon.displayed_image.image.blob.metadata.values_at(:width, :height)
    assert_equal custom_emojis(:partyparrot).image, custom_emojis(:partyparrot).displayed_image
  end

  test "the version changes with each emoji added, renamed or removed" do
    versions = [ CustomEmoji.version ]

    custom_emoji = CustomEmoji.create!(name: "wave", image: image, creator: users(:kevin))
    versions << CustomEmoji.version

    custom_emoji.update!(name: "hello")
    versions << CustomEmoji.version

    custom_emoji.destroy!
    versions << CustomEmoji.version

    versions.each_cons(2) { |before, after| assert_not_equal before, after }
    assert_equal versions.first, versions.last
  end

  test "the version changes when an emoji is swapped for another" do
    before = CustomEmoji.version

    custom_emojis(:hey).destroy!
    CustomEmoji.create!(name: "hey", image: image, creator: users(:kevin))

    assert_not_equal before, CustomEmoji.version
  end

  test "filtering matches names that contain the text, those that start with it first" do
    CustomEmoji.create!(name: "thumbs_up", image: image, creator: users(:kevin))
    CustomEmoji.create!(name: "thumbsxup", image: image, creator: users(:kevin))

    assert_equal %w[ campfire basecamp ], CustomEmoji.filtered_by("Camp").pluck(:name)
    assert_equal %w[ thumbs_up ], CustomEmoji.filtered_by("thumbs_").pluck(:name)
    assert_empty CustomEmoji.filtered_by("%")
  end

  test "an emoji stays when the person who added it is removed" do
    custom_emoji = CustomEmoji.create!(name: "wave", image: image, creator: users(:kevin))

    users(:kevin).destroy!

    assert_nil custom_emoji.reload.creator
  end

  private
    def image
      { io: file_fixture("campfire.png").open, filename: "campfire.png", content_type: "image/png" }
    end
end
