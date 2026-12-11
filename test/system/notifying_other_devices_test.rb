require "application_system_test_case"

# A page names its device to the server by its push subscription's endpoint, so that a new message skips only the
# device showing the room. The test browser can't subscribe to push, so the page is handed the endpoint of a laptop
# subscription the test makes.
class NotifyingOtherDevicesTest < ApplicationSystemTestCase
  setup do
    @laptop = users(:jz).push_subscriptions.create! endpoint: "https://fcm.googleapis.com/fcm/send/jz-laptop", p256dh_key: "key", auth_key: "auth"
    @phone = users(:jz).push_subscriptions.create! endpoint: "https://web.push.apple.com/jz-phone", p256dh_key: "key", auth_key: "auth"

    sign_in "jz@37signals.com"
  end

  test "a new message pushes to the phone but not to the laptop that has the room open" do
    on_laptop { join_room rooms(:designers) }
    assert_laptop_present

    pushed = pushed_subscriptions { post_to_designers }

    assert_includes pushed, @phone
    assert_not_includes pushed, @laptop
  end

  test "the laptop is notified again as soon as its page is hidden" do
    on_laptop { join_room rooms(:designers) }
    assert_laptop_present

    hide_page
    assert_laptop_present false, wait: 2 # Well inside the five seconds a hidden page used to wait.

    assert_includes pushed_subscriptions { post_to_designers }, @laptop
  end

  private
    def on_laptop
      endpoint = @laptop.endpoint.to_json
      script = page.driver.browser.execute_cdp "Page.addScriptToEvaluateOnNewDocument", source: <<~JS
        navigator.serviceWorker.getRegistration = async () => ({ pushManager: { getSubscription: async () => ({ endpoint: #{endpoint} }) } })
      JS

      yield
    ensure
      page.driver.browser.execute_cdp "Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"] if script
    end

    def hide_page
      page.execute_script <<~JS
        Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true })
        document.dispatchEvent(new Event("visibilitychange"))
      JS
    end

    def assert_laptop_present(present = true, wait: 7)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait

      until Push::Subscription::Presence.current.exists?(push_subscription: @laptop, room: rooms(:designers)) == present
        flunk "Expected the laptop to be #{present ? "present" : "absent"} in Designers within #{wait}s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.1
      end
    end

    def post_to_designers
      rooms(:designers).messages.create! body: "Morning", client_message_id: SecureRandom.uuid, creator: users(:david)
    end

    def pushed_subscriptions(&block)
      queued = []
      Rails.configuration.x.web_push_pool.stubs(:queue).with { |_payload, subscriptions| queued.concat subscriptions.to_a }
      perform_enqueued_jobs(only: Room::PushMessageJob, &block)
      queued
    end
end
