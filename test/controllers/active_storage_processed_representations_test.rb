require "test_helper"

class ActiveStorageProcessedRepresentationsTest < ActionDispatch::IntegrationTest
  test "a representation made before is served" do
    picture = ActiveStorage::Blob.create_and_upload!(io: file_fixture("moon.jpg").open, filename: "moon.jpg", content_type: "image/jpeg")
    variant = picture.variant(resize_to_limit: [ 100, 100 ]).processed

    get rails_representation_path(variant)

    assert_response :redirect
  end

  test "a representation isn't made on request" do
    picture = ActiveStorage::Blob.create_and_upload!(io: file_fixture("moon.jpg").open, filename: "moon.jpg", content_type: "image/jpeg")
    variant = picture.variant(resize_to_limit: [ 100, 100 ])

    get rails_representation_path(variant)

    assert_response :not_found
    assert_not variant.processed?
  end

  test "a video's preview made before is served" do
    video = ActiveStorage::Blob.create_and_upload!(io: file_fixture("alpha-centuri.mov").open, filename: "alpha-centuri.mov", content_type: "video/quicktime")
    preview = video.preview(resize_to_limit: [ 100, 100 ]).processed

    get rails_representation_path(preview)

    assert_response :redirect
  end

  test "a video's preview isn't made on request" do
    video = ActiveStorage::Blob.create_and_upload!(io: file_fixture("alpha-centuri.mov").open, filename: "alpha-centuri.mov", content_type: "video/quicktime")
    preview = video.preview(resize_to_limit: [ 100, 100 ])

    get rails_representation_path(preview)

    assert_response :not_found
    assert_not preview.processed?
  end

  test "a video's preview whose frame alone was drawn isn't finished on request" do
    video = ActiveStorage::Blob.create_and_upload!(io: file_fixture("alpha-centuri.mov").open, filename: "alpha-centuri.mov", content_type: "video/quicktime")
    preview = video.preview(resize_to_limit: [ 100, 100 ])
    # The frame without its variant, as a poster that failed to resize leaves it
    preview.blob.preview_image.attach io: file_fixture("moon.jpg").open, filename: "frame.jpg", content_type: "image/jpeg"

    get rails_representation_path(preview)

    assert_response :not_found
    assert_not preview.image.variant(preview.variation).processed?
  end

  test "a message's thumbnail is served" do
    message = rooms(:designers).messages.create_with_attachment! \
      creator: users(:david), client_message_id: "moon", attachment: fixture_file_upload("moon.jpg", "image/jpeg")

    get rails_representation_path(message.attachment.representation(:thumb))

    assert_response :redirect
  end
end
