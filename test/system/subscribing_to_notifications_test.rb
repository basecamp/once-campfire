require "application_system_test_case"

class SubscribingToNotificationsTest < ApplicationSystemTestCase
  setup do
    sign_in "kevin@37signals.com"
    page.driver.browser.execute_cdp "Browser.grantPermissions", permissions: [ "notifications" ], origin: root_url.chomp("/")
    @scripts = [ fail_like_a_browser_without_a_push_service ]
  end

  teardown do
    page.driver.browser.execute_cdp "Browser.resetPermissions"
    @scripts.each { page.driver.browser.execute_cdp "Page.removeScriptToEvaluateOnNewDocument", identifier: it }
  end

  test "a browser without a push service explains why notifications can't be turned on" do
    join_room rooms(:hq)
    click_on "Notification settings for this room"

    dialog = find("dialog[open]")
    assert_equal "This browser can’t get notifications", find(id: dialog["aria-labelledby"]).text

    within dialog do
      assert_text "Use another browser"
      assert_no_text "Brave"
    end
  end

  test "Brave explains how to turn its push service on" do
    @scripts << add_script("navigator.brave = { isBrave: async () => true }")

    join_room rooms(:hq)
    click_on "Notification settings for this room"

    within "dialog[open]" do
      assert_text "turn on Use Google services for push messaging, then restart Brave"
      assert_no_text "Use another browser"
    end
  end

  private
    # Headless Chrome subscribes through Google's push service, so fail the way Brave does with it turned off.
    # The browser is shared with other system tests, so teardown removes this again.
    def fail_like_a_browser_without_a_push_service
      add_script <<~JS
        PushManager.prototype.subscribe = async () => {
          throw new DOMException("Registration failed - push service error", "AbortError")
        }
      JS
    end

    def add_script(source)
      page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: source)["identifier"]
    end
end
