require "application_system_test_case"

class PendingMessagesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
    join_room rooms(:designers)
  end

  test "a message on its way shows the text as it was typed" do
    text = %(sed 's/a/$&/' and echo $'b' and $$ and $` and $messageTimestamp$ end)
    # The template carries the author's name, which can look like a placeholder too, or like an object's own method.
    users(:jz).update!(name: "J$Z$ $constructor$")
    join_room rooms(:designers)
    messages_before = all(".message", visible: :all).size

    # The server holds the message longer than the wait below, so the page shows it pending meanwhile.
    Message.define_singleton_method(:create_with_attachment!) { |attributes| sleep 3; super(attributes) }
    type_in_composer text
    click_on "send"

    assert_selector "[data-pending-message] .lexxy-content", exact_text: text
    assert_selector "[data-pending-message] .message__author", exact_text: "J$Z$ $constructor$"
    assert_equal messages_before + 1, all(".message", visible: :all).size

    assert_selector ".message[data-message-id]:not([data-pending-message]) .lexxy-content", exact_text: text, wait: 10
    assert_no_selector "[data-pending-message]", visible: :all
  ensure
    Message.singleton_class.remove_method(:create_with_attachment!)
  end

  test "a message that can't be sent keeps the text as it was typed" do
    text = %(sed 's/a/$&/' and echo $'b' and $$ and $` and $messageTimestamp$ end)

    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    type_in_composer text
    click_on "send"

    assert_selector ".message--failed .lexxy-content", exact_text: text
  ensure
    page.driver.browser.delete_network_conditions
  end

  test "a message isn't lost when the next one is sent before it left the browser" do
    holding_back_posts_of "Held one" do
      join_room rooms(:designers)

      send_message_without_waiting "Held one"
      send_message_without_waiting "Next one"

      assert_selector ".message[data-message-id]:not([data-pending-message]) .message__body", text: "Held one", wait: 5
      assert_selector ".message[data-message-id]:not([data-pending-message]) .message__body", text: "Next one"
    end

    assert_no_selector ".message--failed"
    assert_equal [ "Held one", "Next one" ], rooms(:designers).messages.ordered.last(2).map { it.plain_text_body.strip }
  end

  test "sending to a deleted room says so and marks the message failed" do
    rooms(:designers).destroy!

    send_message_without_waiting "Anyone here?"

    within ".composer" do
      assert_text "This room was deleted."
      assert_no_selector "form"
    end
    assert_selector ".message--failed .message__body", text: "Anyone here?"
  end

  private
    def send_message_without_waiting(text)
      type_in_composer text
      press_in_composer :enter
      assert_no_selector "#composer lexxy-editor", text: text
    end

    def holding_back_posts_of(text, seconds: 1.5)
      script = page.driver.browser.execute_cdp "Page.addScriptToEvaluateOnNewDocument", source: <<~JS
        {
          const fetch = window.fetch
          window.fetch = (resource, options = {}) => {
            if (!String(options.body?.get?.("message[body]")).includes(#{text.to_json})) return fetch(resource, options)

            return new Promise((resolve, reject) => {
              const timer = setTimeout(() => fetch(resource, options).then(resolve, reject), #{(seconds * 1000).round})
              options.signal?.addEventListener("abort", () => {
                clearTimeout(timer)
                reject(new DOMException("The request was cancelled.", "AbortError"))
              })
            })
          }
        }
      JS

      yield
    ensure
      page.driver.browser.execute_cdp "Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"] if script
    end
end
