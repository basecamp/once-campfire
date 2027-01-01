require "application_system_test_case"

class CatchingUpTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
  end

  test "after missing more than a page, the room shows every missed message once, in order" do
    join_room rooms(:designers)
    missed = miss_messages(45)

    append_to_messages <<~HTML
      <div class="message message--formatted" id="#{dom_id(missed[42])}" data-message-id="#{missed[42].id}" data-sort-value="#{missed[42].created_at.to_fs(:epoch)}"><div class="message__body">Early copy</div></div>
    HTML
    reconnect

    assert_message_text "Missed 44", wait: 30
    assert_equal (0..44).to_a, missed_messages_shown
    assert_no_message_text "Early copy"
  end

  test "paging past a message being edited leaves it as it is" do
    join_room rooms(:designers)
    missed = miss_messages(85)

    append_to_messages <<~HTML
      <div class="message message--formatted" id="#{dom_id(missed[42])}" data-message-id="#{missed[42].id}" data-sort-value="#{missed[42].created_at.to_fs(:epoch)}"><div class="message__body-content--editing">Draft</div></div>
    HTML
    reconnect

    assert_message_text "Missed 79", wait: 30
    scroll_to find(".message__body", text: "Missed 79")
    assert_message_text "Missed 84"
    assert_selector "##{dom_id(missed[42])} .message__body-content--editing", text: "Draft"
  end

  test "catching up leaves a message being edited as it is" do
    # Fixture messages and rooms are stamped within the same millisecond, so the refresh would count the message as edited
    rooms(:designers).touch
    join_room rooms(:designers)
    within_message messages(:third) do
      reveal_message_actions
      find(".message__edit-btn").click
    end
    assert_selector "##{dom_id(messages(:third))} .message__body-content--editing"

    miss_messages 45
    reconnect

    assert_message_text "Missed 44", wait: 30
    assert_selector "##{dom_id(messages(:third))} .message__body-content--editing"
  end

  test "messages that arrive while the list isn't at its end wait, then show in order" do
    # Enough history after the message that the end of the page around it stays below the fold.
    earlier = miss_messages(60, label: "Earlier")
    visit room_at_message_url(rooms(:designers), messages(:first))
    wait_for_cable_connection

    arrived_at = Time.current
    Turbo::StreamsChannel.broadcast_stream_to rooms(:designers), :messages, content: <<~HTML
      <turbo-stream action="append" target="#{dom_id(rooms(:designers), :messages)}"><template>
        <div class="message message--formatted" id="message_999996" data-message-id="999996" data-sort-value="#{earlier[5].created_at.to_fs(:epoch)}"><div class="message__body">Held for long</div></div>
        <div class="message message--formatted" id="message_999997" data-message-id="999997" data-sort-value="#{(arrived_at + 0.002).to_fs(:epoch)}"><div class="message__body">Deleted while held</div></div>
        <div class="message message--formatted" id="message_999998" data-message-id="999998" data-sort-value="#{(arrived_at + 0.001).to_fs(:epoch)}"><div class="message__body">Arrived second</div></div>
        <div class="message message--formatted" id="message_999999" data-message-id="999999" data-sort-value="#{arrived_at.to_fs(:epoch)}"><div class="message__body">Arrived first</div></div>
      </template></turbo-stream>
      <turbo-stream action="remove" target="message_999997"></turbo-stream>
    HTML

    assert_selector ".message-area__return-to-latest", visible: true, wait: 10
    assert_no_message_text "Arrived first"
    assert_selector ".search-highlight", text: messages(:first).plain_text_body

    send_message "Mine"

    last_three = all("##{dom_id(rooms(:designers), :messages)} > .message").last(3).map(&:text)
    assert_equal [ "Arrived first", "Arrived second" ], last_three.first(2)
    assert_match "Mine", last_three.last
    assert_no_message_text "Held for long"
    assert_no_message_text "Deleted while held"
  end

  test "jumping to the newest message can be tried again when it fails" do
    miss_messages 60
    visit room_at_message_url(rooms(:designers), messages(:first))
    wait_for_cable_connection

    send_message_from_kevin "The newest"

    fail_requests_to "/messages"
    click_on "Jump to newest message"
    assert_no_message_text "The newest"

    let_requests_through
    click_on "Jump to newest message"
    assert_message_text "The newest"
    assert_message_text "Missed 59"
  end

  test "jumping to the newest message leaves out a page asked for before it" do
    miss_messages 100
    visit room_at_message_url(rooms(:designers), messages(:first))
    wait_for_cable_connection
    send_message_from_kevin "The newest"

    hold_answer_to "after=" do
      scroll_to all("##{dom_id(rooms(:designers), :messages)} > .message").last
      assert_answer_held
      click_on "Jump to newest message"
      assert_message_text "The newest"
    end

    send_message "Mine"
    assert_equal (61..99).to_a, missed_messages_shown
  end

  test "a message and its file sent from far up jump to the newest one once" do
    miss_messages 60
    visit room_at_message_url(rooms(:designers), messages(:first))
    wait_for_cable_connection
    count_jumps

    find("input[type=file][data-action~='composer#filePicked']", visible: :all).set(file_fixture("moon.jpg").to_s)
    assert_selector ".composer__file", text: "moon"
    send_message "The moon"

    assert_selector ".message__attachment", wait: 10
    assert_message_text "The moon"
    assert_equal 1, evaluate_script("jumps")
  end

  private
    def send_message_from_kevin(text)
      using_session("Kevin") do
        sign_in "kevin@37signals.com"
        join_room rooms(:designers)
        send_message text
      end
    end

    def count_jumps
      execute_script <<~JS
        const fetch = window.fetch
        window.jumps = 0
        window.fetch = (url, options) => {
          if (options.method === "GET" && String(url).endsWith("/messages")) window.jumps++
          return fetch(url, options)
        }
      JS
    end

    # Created without the controller, so none of them is broadcast: this browser misses them all live.
    def miss_messages(count, label: "Missed")
      count.times.map do |i|
        rooms(:designers).messages.create!(creator: users(:kevin), body: "#{label} #{i}", client_message_id: "#{label.downcase}-#{i}")
      end
    end

    # Without a prompt reconnect, Action Cable's monitor notices the dropped socket only after its stale threshold.
    def reconnect
      ActionCable.server.remote_connections.where(current_user: users(:jz)).disconnect(reconnect: true)
    end

    def missed_messages_shown
      all(".message__body", text: /Missed \d+/).map { |body| body.text[/Missed (\d+)/, 1].to_i }
    end

    def append_to_messages(html)
      page.execute_script("document.getElementById(arguments[0]).insertAdjacentHTML('beforeend', arguments[1])", dom_id(rooms(:designers), :messages), html)
    end

    def assert_no_message_text(text)
      assert_no_selector ".message__body", text: text
    end
end
