require "application_system_test_case"

class PresenceTest < ApplicationSystemTestCase
  setup do
    @membership = memberships(:jz_designers)
    @presence_subscriptions = Concurrent::AtomicFixnum.new
    @confirmations = ActiveSupport::Notifications.subscribe("transmit_subscription_confirmation.action_cable") do |event|
      @presence_subscriptions.increment if event.payload[:channel_class] == "PresenceChannel"
    end

    sign_in "jz@37signals.com"
  end

  teardown do
    ActiveSupport::Notifications.unsubscribe @confirmations
  end

  test "a hidden page whose connection comes back stops counting as present" do
    join_room rooms(:designers)
    assert_present

    hide_page
    assert_absent

    reconnect # Subscribing again marks the member present, and the hidden page then says it's absent once more.
    assert_absent
  end

  test "a visible page whose connection comes back still counts as present" do
    join_room rooms(:designers)
    assert_present

    users(:jz).reset_remote_connections
    assert_no_selector "turbo-cable-stream-source[connected]", visible: false
    assert_selector "turbo-cable-stream-source[connected]", count: 3, visible: false, wait: 30
    assert_present

    sleep 1 # Long enough for a page that took itself for hidden to have said it's absent.
    assert_present wait: 0
  end

  test "a page shown again after its connection came back while hidden counts once" do
    join_room rooms(:designers)
    assert_present

    hide_page
    assert_absent

    reconnect
    show_page

    sleep 6 # Past the moment a page shown again reports itself present.
    assert_equal 1, @membership.reload.connections
  end

  test "a page opened hidden doesn't count as present" do
    load_pages_hidden do
      join_room rooms(:designers)
    end

    assert_absent
  end

  private
    # A hidden page says it's absent as soon as its subscription is confirmed again, too soon to see it present in
    # between, so wait for the confirmation itself.
    def reconnect
      subscribed = @presence_subscriptions.value
      users(:jz).reset_remote_connections

      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30
      until @presence_subscriptions.value > subscribed
        flunk "Expected the page to subscribe to its presence again within 30s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.1
      end
    end

    def hide_page
      page.execute_script <<~JS
        Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true })
        document.dispatchEvent(new Event("visibilitychange"))
      JS
    end

    def show_page
      page.execute_script <<~JS
        delete document.visibilityState
        document.dispatchEvent(new Event("visibilitychange"))
      JS
    end

    def load_pages_hidden
      script = page.driver.browser.execute_cdp "Page.addScriptToEvaluateOnNewDocument",
        source: %(Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true }))

      yield
    ensure
      page.driver.browser.execute_cdp "Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"] if script
    end

    # A page reports itself present again five seconds after it's shown, so the default wait leaves some margin.
    def assert_present(wait: 7)
      assert_membership_connected true, wait: wait
    end

    def assert_absent(wait: 7)
      assert_membership_connected false, wait: wait
    end

    def assert_membership_connected(connected, wait:)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait

      until @membership.reload.connected? == connected
        if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
          flunk "Expected #{@membership.user.name} to be #{connected ? "present" : "absent"} in #{@membership.room.name} within #{wait}s"
        end

        sleep 0.1
      end
    end
end
