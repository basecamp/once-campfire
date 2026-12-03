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
    options.add_argument "--use-fake-device-for-media-stream"
    options.add_argument "--use-fake-ui-for-media-stream"
  end

  include SystemTestHelper
  include RichTextEditorHelper
end

# Chrome 158 rejects origin "*" in Storage.clearDataForOrigin, which Capybara
# 3.40 sends when it resets a session (teamcapybara/capybara#2865). When Chrome
# rejects it, clear cookies browser-wide and the other requested storage types
# for the Capybara server origin, where Campfire's system tests write drafts.
module ChromeResetWithoutWildcardOrigin
  private
    def execute_cdp(cmd, params = {})
      super
    rescue Selenium::WebDriver::Error::InvalidArgumentError
      raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      storage_types = params[:storageTypes].to_s.split(",")
      super("Network.clearBrowserCookies") if storage_types.delete("cookies")

      if storage_types.any? && (server = Capybara.current_session.server)
        super(cmd, origin: server.base_url, storageTypes: storage_types.join(","))
      end
    end
end

Capybara::Selenium::Driver::ChromeDriver.prepend ChromeResetWithoutWildcardOrigin
