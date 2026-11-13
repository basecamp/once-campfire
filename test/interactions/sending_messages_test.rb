require "application_interaction_test_case"

class SendingMessagesTest < ApplicationInteractionTestCase
  setup do
    sign_in "jz@37signals.com"
    join_room rooms(:designers)
  end

  test "sending messages between two users" do
    using_session("Kevin") do
      sign_in "kevin@37signals.com"
      join_room rooms(:designers)
    end

    join_room rooms(:designers)
    send_message "Is this thing on?"

    # The optimistic pending message is reconciled with the server broadcast even
    # though they no longer share a DOM id: exactly one element, no duplicate.
    assert_selector ".message__body", text: "Is this thing on?", count: 1
    assert_no_selector "[data-pending-message]"

    using_session("Kevin") do
      join_room rooms(:designers)
      assert_message_text "Is this thing on?"

      send_message "👍👍"
    end

    join_room rooms(:designers)
    assert_message_text "👍👍"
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

  test "editing messages" do
    using_session("Kevin") do
      sign_in "kevin@37signals.com"
      join_room rooms(:designers)
    end

    within_message messages(:third) do
      reveal_message_actions
      find(".message__edit-btn").click
      fill_in_rich_text_area "message_body", with: "Redacted!"
      click_on "Save changes"
    end

    using_session("Kevin") do
      join_room rooms(:designers)

      assert_message_text "Redacted!"
    end
  end

  test "deleting messages" do
    using_session("Kevin") do
      sign_in "kevin@37signals.com"
      join_room rooms(:designers)

      assert_message_text "Third time's a charm."
    end

    within_message messages(:third) do
      reveal_message_actions
      find(".message__edit-btn").click

      accept_confirm do
        click_on "Delete message"
      end
    end

    using_session("Kevin") do
      assert_message_text "Third time's a charm.", count: 0
    end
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

  test "sending a message after the session ended leads to signing in" do
    users(:jz).sessions.destroy_all

    send_message_without_waiting "Still there?"

    assert_current_path new_session_path
  end

  test "sending a message stops showing its author as typing" do
    using_session("Kevin") do
      sign_in "kevin@37signals.com"
      join_room rooms(:designers)
      type_in_composer "On my way"
    end

    assert_selector ".typing-indicator--active", text: "Kevin"

    using_session("Kevin") do
      press_in_composer :enter
    end

    assert_no_selector ".typing-indicator--active", wait: 3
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
