require "application_system_test_case"

class ChoosingAColorSchemeTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
  end

  test "picking a color scheme overrides the device's, on this browser, until going back to the device's" do
    emulate_device_color_scheme "light"
    visit user_profile_url
    assert_background "light"

    choose "Always dark", allow_label_click: true
    assert_background "dark"

    visit user_profile_url
    assert_background "dark"
    assert_checked_field "Always dark", visible: :all
    assert_theme_color "#000000"

    emulate_device_color_scheme "dark"
    choose "Always light", allow_label_click: true
    assert_background "light"

    choose "Same as device", allow_label_click: true
    assert_background "dark"

    visit user_profile_url
    assert_background "dark"
    assert_checked_field "Same as device", visible: :all
    assert_selector "meta[name='theme-color'][media='(prefers-color-scheme: dark)'][content='#000000']", visible: :hidden
    assert_selector "meta[name='theme-color'][media='(prefers-color-scheme: light)'][content='#ffffff']", visible: :hidden
  end

  test "a color scheme picked in another tab applies on the next page, or when coming back to the tab" do
    emulate_device_color_scheme "light"
    join_room rooms(:designers)
    assert_background "light"

    page.execute_script "document.cookie = 'color_scheme=dark; path=/'; window.sameDocument = true"
    click_on "HQ"

    assert_current_path room_path(rooms(:hq))
    assert_background "dark"
    assert_theme_color "#000000"
    assert page.evaluate_script("window.sameDocument"), "Turbo didn't keep the page"

    visit user_profile_url
    assert_checked_field "Always dark", visible: :all

    page.execute_script "document.cookie = 'color_scheme=light; path=/'; document.dispatchEvent(new Event('visibilitychange'))"
    assert_background "light"
    assert_checked_field "Always light", visible: :all
    assert_theme_color "#ffffff"
  end

  teardown do
    emulate_device_color_scheme nil
  end

  private
    def assert_theme_color(color)
      assert_selector "meta[name='theme-color'][media='all'][content='#{color}']", visible: :hidden
      assert_selector "meta[name='theme-color'][media='not all']", visible: :hidden
    end

    def emulate_device_color_scheme(scheme)
      page.driver.browser.execute_cdp "Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: scheme.to_s } ]
    end

    def assert_background(scheme)
      color = { "light" => "oklch(1 0 0)", "dark" => "oklch(0 0 0)" }.fetch(scheme)

      page.document.synchronize do
        background = page.evaluate_script("getComputedStyle(document.body).backgroundColor")
        if background != color
          raise Capybara::ExpectationNotMet, "The background is #{background}"
        end
      end
    end
end
