require "application_system_test_case"

class SavingTheTimeZoneTest < ApplicationSystemTestCase
  test "the browser's time zone is saved for the daily digest" do
    page.driver.browser.execute_cdp "Emulation.setTimezoneOverride", timezoneId: "Asia/Tokyo"
    sign_in "kevin@37signals.com"

    page.document.synchronize do
      if (time_zone = users(:kevin).reload.time_zone) != ActiveSupport::TimeZone["Asia/Tokyo"]
        raise Capybara::ExpectationNotMet, "The saved time zone is #{time_zone.name}"
      end
    end
  end
end
