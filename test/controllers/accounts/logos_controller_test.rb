require "test_helper"
require "vips"

class Accounts::LogosControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "show stock" do
    get account_logo_url
    assert_valid_png_response size: 512
  end

  test "show stock small size" do
    get account_logo_url(size: :small)
    assert_valid_png_response size: 192
  end

  test "show custom" do
    accounts(:signal).update! logo: fixture_file_upload("moon.jpg", "image/jpeg")

    get account_logo_url
    assert_valid_png_response size: 512
  end

  test "show custom small size" do
    accounts(:signal).update! logo: fixture_file_upload("moon.jpg", "image/jpeg")

    get account_logo_url(size: :small)
    assert_valid_png_response size: 192
  end

  test "show custom from a bucket redirects to it, without an ETag to answer a 304 with" do
    accounts(:signal).update! logo: fixture_file_upload("moon.jpg", "image/jpeg")
    get account_logo_url(size: :small)
    etag = @response.headers["ETag"]

    with_files_in_a_bucket do
      get account_logo_url(size: :small), headers: { "If-None-Match" => etag }
    end

    assert_response :redirect
    assert_match %r{\Ahttps://campfire\.s3\.amazonaws\.com/\w+\?.*X-Amz-Expires=86400}, @response.headers["Location"]
    assert_nil @response.headers["ETag"]
    assert_equal "max-age=300, public", @response.headers["Cache-Control"]
  end

  test "show stock from a bucket" do
    with_files_in_a_bucket do
      get account_logo_url
    end

    assert_valid_png_response size: 512
  end

  test "show stock when custom logo cannot be resized" do
    accounts(:signal).update! logo: fixture_file_upload("pixel.bmp", "image/bmp")

    get account_logo_url
    assert_valid_png_response size: 512
  end

  test "destroy" do
    accounts(:signal).update! logo: fixture_file_upload("moon.jpg", "image/jpeg")

    delete account_logo_url
    assert_redirected_to edit_account_url
    assert_not accounts(:signal).reload.logo.attached?
  end

  private
    def assert_valid_png_response(size:)
      assert_equal @response.headers["content-type"], "image/png"

      image = ::Vips::Image.new_from_buffer(@response.body, "")
      assert_equal size, image.width
      assert_equal size, image.height
    end
end
