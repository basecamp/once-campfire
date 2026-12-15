require "application_system_test_case"

class SharingFilesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"

    @moon = post_file "moon.jpg", "image/jpeg"
    @campfire = post_file "campfire.png", "image/png"
  end

  test "sharing a picture shares it under its own name" do
    with_share_sheet do
      join_room rooms(:designers)
      open_lightbox @moon
      share_button.click

      assert_shared [ "moon.jpg" ]
      assert_no_selector ".lightbox__btn--share[aria-busy='true']"
    end
  end

  test "a picture that took too long to download for the browser waits for another tap" do
    with_share_sheet refusing: 1 do
      join_room rooms(:designers)
      open_lightbox @moon
      share_button.click

      assert_selector ".lightbox__btn--share[aria-label='Ready, tap to share']"
      assert_shared []

      share_button.click

      assert_shared [ "moon.jpg" ]
      assert_no_selector ".lightbox__btn--share[aria-label='Ready, tap to share']"
    end
  end

  test "moving to another picture drops the one waiting for another tap" do
    with_share_sheet refusing: 1 do
      join_room rooms(:designers)
      open_lightbox @moon
      share_button.click
      assert_selector ".lightbox__btn--share[aria-label='Ready, tap to share']"

      find("body").send_keys(:escape)
      assert_selector ".lightbox__btn--share[data-web-share-files-value='']", visible: :hidden
      open_lightbox @campfire
      assert_no_selector ".lightbox__btn--share[aria-label='Ready, tap to share']"
      share_button.click

      assert_shared [ "campfire.png" ]
    end
  end

  test "tapping again while the share sheet opens shares the picture once" do
    with_share_sheet do
      join_room rooms(:designers)
      open_lightbox @moon
      share_button.click
      wait_for_share_sheet
      share_button.click
      assert_no_selector ".lightbox__btn--share[data-web-share-state-value='failed']", wait: 0

      assert_shared [ "moon.jpg" ]
    end
  end

  test "a download that fails says the picture couldn't be shared" do
    with_share_sheet do
      join_room rooms(:designers)
      open_lightbox @moon
      blocking_files { share_button.click }

      assert_shared []
    end
  end

  test "a file the browser can't share has no share button" do
    zip = post_file "slack_export.zip", "application/zip"

    with_share_sheet do
      join_room rooms(:designers)

      within "##{dom_id(zip)} .message__body-content" do
        assert_selector "a[href*='slack_export.zip']"
        assert_no_selector "[data-controller='web-share']"
      end
    end
  end

  private
    def post_file(filename, content_type)
      rooms(:designers).messages.create_with_attachment! creator: users(:jz), client_message_id: filename,
        attachment: { io: file_fixture(filename).open, filename: filename, content_type: content_type }
    end

    # Headless Chrome has no share sheet. The stand-in refuses a share the way a browser does when the tap that asked for
    # it is too long ago, or when another share is still open, and it can't share zips, as Chrome can't.
    def with_share_sheet(refusing: 0)
      script = page.driver.browser.execute_cdp "Page.addScriptToEvaluateOnNewDocument", source: <<~JS
        window.sharedFiles = []
        let refusals = #{refusing}
        window.shareSheetOpen = false

        navigator.canShare = ({ files = [] }) => files.every(file => !file.name.endsWith(".zip"))
        navigator.share = async ({ files }) => {
          if (refusals > 0) {
            refusals--
            throw new DOMException("Permission denied", "NotAllowedError")
          } else if (window.shareSheetOpen) {
            throw new DOMException("A share is already in progress", "InvalidStateError")
          }

          window.shareSheetOpen = true
          await new Promise(resolve => setTimeout(resolve, 1000))
          window.shareSheetOpen = false
          window.sharedFiles.push(...files.map(file => file.name))
        }
      JS

      yield
    ensure
      page.driver.browser.execute_cdp "Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"] if script
    end

    def blocking_files
      page.driver.browser.execute_cdp "Network.enable"
      page.driver.browser.execute_cdp "Network.setBlockedURLs", urls: [ "*/rails/active_storage/*" ]
      yield
      assert_selector ".lightbox__btn--share[aria-label=\"Couldn't share this file\"]"
    ensure
      page.driver.browser.execute_cdp "Network.setBlockedURLs", urls: []
    end

    def open_lightbox(message)
      find("##{dom_id(message)} .message__body-content [data-action~='lightbox#open']").click
    end

    def share_button
      find(".lightbox__btn--share")
    end

    def wait_for_share_sheet
      page.document.synchronize do
        raise Capybara::ExpectationNotMet, "The share sheet didn't open" unless page.evaluate_script("window.shareSheetOpen")
      end
    end

    def assert_shared(filenames)
      # Each share downloads the file, then the stand-in share sheet stays open for a second
      page.document.synchronize(10) do
        shared = page.evaluate_script("window.sharedFiles")
        raise Capybara::ExpectationNotMet, "Shared #{shared}" unless shared == filenames
      end
    end
end
