require "application_system_test_case"

class SendingMessagesTest < ApplicationSystemTestCase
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

    users(:jz).sessions.destroy_all
    type_in_composer text
    click_on "send"

    assert_selector ".message--failed .lexxy-content", exact_text: text
    assert_selector ".message--failed .btn", text: "Not sent. Try again"
  end

  test "a message sent while offline is posted once the connection comes back" do
    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    fill_in_rich_text_area "message_body", with: "Sent in a tunnel"
    click_on "send"

    assert_selector "[data-pending-message] .message__body", text: "Sent in a tunnel"
    sleep 1.5
    assert_no_selector ".message--failed"

    page.driver.browser.delete_network_conditions

    assert_posted_message "Sent in a tunnel"
    assert_equal 1, rooms(:designers).messages.where(creator: users(:jz)).count { it.plain_text_body == "Sent in a tunnel" }
  ensure
    page.driver.browser.delete_network_conditions
  end

  test "a message is sent again while the server is restarting, and posted once" do
    answer_first_messages_with 502, count: 2

    fill_in_rich_text_area "message_body", with: "Through the deploy"
    click_on "send"

    assert_posted_message "Through the deploy"
    assert_selector ".lexxy-content", exact_text: "Through the deploy", count: 1
    assert_equal 1, rooms(:designers).messages.where(creator: users(:jz)).count { it.plain_text_body == "Through the deploy" }
  end

  test "a message the server refused is sent again on asking" do
    answer_first_messages_with 422, count: 1

    fill_in_rich_text_area "message_body", with: "Second time lucky"
    click_on "send"
    click_on "Not sent. Try again"

    assert_posted_message "Second time lucky"
    assert_no_selector ".message--failed"
  end

  test "messages held up by a retry are posted in the order they were written" do
    answer_first_messages_with 502, count: 1

    fill_in_rich_text_area "message_body", with: "First"
    click_on "send"
    assert_selector "[data-pending-message] .lexxy-content", exact_text: "First"
    fill_in_rich_text_area "message_body", with: "Second"
    click_on "send"

    assert_posted_message "First"
    assert_posted_message "Second"
    assert_equal %w[ First Second ], rooms(:designers).messages.where(creator: users(:jz)).ordered.last(2).map(&:plain_text_body)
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
      click_on "Save", exact: true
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
        click_on "Delete", exact: true
      end
    end

    using_session("Kevin") do
      assert_message_text "Third time's a charm.", count: 0
    end
  end

  private
    def assert_posted_message(text)
      assert_selector ".message[data-message-id]:not([data-pending-message]) .lexxy-content", exact_text: text, wait: 10
    end

    # Stands in for the proxy in front of the app, which answers for it while it restarts.
    def answer_first_messages_with(status, count:)
      page.execute_script(<<~JS, status, count)
        const [ status, count ] = arguments
        const fetch = window.fetch
        let answered = 0

        window.fetch = function(url, options = {}) {
          if (options.method === "POST" && String(url).endsWith("/messages") && answered < count) {
            answered++
            return Promise.resolve(new Response("<html>Unavailable</html>", { status, headers: { "Content-Type": "text/html" } }))
          }
          return fetch.call(this, url, options)
        }
      JS
    end
end
