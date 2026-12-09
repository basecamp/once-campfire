require "test_helper"

class Users::AvatarsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "show initials" do
    get user_avatar_url(users(:kevin).avatar_token)
    assert_select "text", text: "K"
  end

  test "show image" do
    users(:kevin).update! avatar: fixture_file_upload("moon.jpg", "image/jpeg")
    get user_avatar_url(users(:kevin).avatar_token)

    assert_response :success
    assert_equal "image/webp", @response.content_type
  end

  test "show image from a bucket redirects to it, without an ETag to answer a 304 with" do
    users(:kevin).update! avatar: fixture_file_upload("moon.jpg", "image/jpeg")
    get user_avatar_url(users(:kevin).avatar_token)
    etag = @response.headers["ETag"]

    with_files_in_a_bucket do
      get user_avatar_url(users(:kevin).avatar_token), headers: { "If-None-Match" => etag }
    end

    assert_response :redirect
    assert_match %r{\Ahttps://campfire\.s3\.amazonaws\.com/\w+\?.*X-Amz-Expires=86400}, @response.headers["Location"]
    assert_nil @response.headers["ETag"]
    assert_equal "max-age=14400, public", @response.headers["Cache-Control"]
  end

  test "show initials from a bucket" do
    with_files_in_a_bucket do
      get user_avatar_url(users(:kevin).avatar_token)
    end

    assert_select "text", text: "K"
  end

  test "show initials when image cannot be resized" do
    users(:kevin).update! avatar: fixture_file_upload("pixel.bmp", "image/bmp")
    get user_avatar_url(users(:kevin).avatar_token)

    assert_response :success
    assert_select "text", text: "K"
  end

  test "show image with invalid token responds 404" do
    get user_avatar_url("not-a-valid-token")

    assert_response :not_found
  end
end
