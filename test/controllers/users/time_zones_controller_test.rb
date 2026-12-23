require "test_helper"

class Users::TimeZonesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
  end

  test "update saves the browser's time zone" do
    put user_time_zone_url, params: { time_zone: "America/Chicago" }

    assert_response :no_content
    assert_equal ActiveSupport::TimeZone["America/Chicago"], users(:kevin).reload.time_zone
  end

  test "update rejects a time zone that doesn't exist" do
    put user_time_zone_url, params: { time_zone: "Mars/Olympus_Mons" }

    assert_response :unprocessable_entity
    assert_equal "UTC", users(:kevin).reload.settings.time_zone
  end

  test "pages tell the browser which time zone is saved" do
    users(:kevin).update!(settings: { time_zone: "America/Chicago" })
    get user_profile_url

    assert_select "form[action=?][data-time-zone-current-value=?]", user_time_zone_path, "America/Chicago"
  end
end
