require "test_helper"

WebMock.disable!

# Capybara 3.40 resets the browser with Storage.clearDataForOrigin("*"), which
# Chrome 158 rejects. Clear the cookies and the app's local storage instead,
# until https://github.com/teamcapybara/capybara/pull/2868 is released.
module ChromeDriverStorageReset
  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => error
    raise unless error.message.include?("* is not a valid URL")

    execute_cdp "Network.clearBrowserCookies"
    execute_cdp "Storage.clearDataForOrigin", origin: Capybara.current_session.server.base_url, storageTypes: "local_storage"
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend ChromeDriverStorageReset

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ] do |options|
    options.add_argument "--force-prefers-reduced-motion"
  end

  include SystemTestHelper
  include RichTextEditorHelper
end
