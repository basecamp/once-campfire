require "application_system_test_case"

class UploadingFilesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
    join_room rooms(:designers)
  end

  test "a file that can't reach the server is shown as failed" do
    attach_files "moon.jpg"

    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    click_on "send"

    assert_selector ".message--failed .message__pending-upload", text: "moon.jpg"
  ensure
    page.driver.browser.delete_network_conditions
  end

  test "a file over the size limit is shown as failed with the limit, and isn't uploaded" do
    with_max_attachment_size 10.kilobytes do
      join_room rooms(:designers)

      assert_no_difference -> { Message.count } do
        attach_files "moon.jpg"
        click_on "send"

        assert_selector ".message--failed .message__pending-upload", text: "moon.jpg is larger than 10 KB"
      end
    end
  end

  test "a file the server refuses is shown as failed, and the files sent with it still arrive" do
    attach_files "black_hole.jpg", "moon.jpg"
    refuse_first_upload

    click_on "send"

    assert_selector ".message--failed .message__pending-upload", text: "black_hole.jpg"
    assert_posted "moon.jpg"
  end

  test "a file sent after the session ended, as on signing out in another tab, is shown as failed" do
    attach_files "moon.jpg"
    users(:jz).sessions.destroy_all

    click_on "send"

    assert_selector ".message--failed .message__pending-upload", text: "moon.jpg"
  end

  test "a file sent to a room the sender can no longer reach is shown as failed" do
    attach_files "moon.jpg"
    memberships(:jz_designers).destroy

    click_on "send"

    assert_selector ".message--failed .message__pending-upload", text: "moon.jpg"
  end

  private
    def attach_files(*names)
      find("input[type=file][data-action~='composer#filePicked']", visible: :all).set(names.map { file_fixture(it).to_s })
      names.each { assert_selector ".composer__file", text: File.basename(it, ".*") }
    end

    def assert_posted(filename, wait: 10)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait

      until rooms(:designers).messages.joins(attachment_attachment: :blob).exists?(active_storage_blobs: { filename: filename })
        flunk "Expected #{filename} to be posted within #{wait}s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.1
      end

      assert_no_selector "[data-pending-message] .message__pending-upload", text: filename
    end

    # The bot endpoint answers 404 for a room that doesn't exist, without raising
    def refuse_first_upload
      page.execute_script(<<~JS)
        const open = XMLHttpRequest.prototype.open
        let refused = false
        XMLHttpRequest.prototype.open = function(method, url, ...rest) {
          if (method === "POST" && !refused) {
            refused = true
            url = "#{room_bot_messages_path(0, "0-nobot")}"
          }
          return open.call(this, method, url, ...rest)
        }
      JS
    end
end
