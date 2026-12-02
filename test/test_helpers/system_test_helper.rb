module SystemTestHelper
  def sign_in(email_address, password = "secret123456")
    visit root_url

    fill_in "email_address", with: email_address
    fill_in "password", with: password

    click_on "log_in"
    assert_selector "#shared_rooms a", text: "Designers"
  end

  def wait_for_cable_connection
    assert_selector "turbo-cable-stream-source[connected]", count: 3, visible: false
  end

  def join_room(room)
    visit room_url(room)
    wait_for_sidebar_reload
    wait_for_cable_connection
  end

  # The sidebar reloads once its channel connects, and the reloaded frame subscribes again, which reopens a connection
  # dropped meanwhile
  def wait_for_sidebar_reload
    page.document.synchronize do
      if sidebar_request_count < 2
        raise Capybara::ExpectationNotMet, "Expected the sidebar to reload after its channel connected"
      end
    end

    assert_selector "turbo-frame#user_sidebar[complete]", visible: false
  end

  def sidebar_request_count
    evaluate_script <<~JS
      performance.getEntriesByType("resource").filter(entry => entry.name.endsWith("/users/me/sidebar")).length
    JS
  end

  def send_message(message)
    fill_in_rich_text_area "message_body", with: message
    click_on "send"
    # Keep job helpers active through the actual response, not the optimistic DOM.
    assert_selector ".message[data-message-id]:not([data-pending-message]) .message__body", text: message
  end

  def within_message(message, &block)
    within "#" + dom_id(message), &block
  end

  def assert_message_text(text, **options)
    assert_selector ".message__body", text: text, **options
  end

  def assert_room_read(room)
    assert_selector "#shared_rooms a", class: "!unread", text: "#{room.name}", wait: 5
  end

  def assert_room_unread(room)
    assert_selector "#shared_rooms a", class: "unread", text: "#{room.name}", wait: 5
  end

  def reveal_message_actions
    find(".message__options-btn").click
    rescue Capybara::ElementNotFound
      find(".message__options-btn", visible: false).hover.click
    ensure
      assert_selector ".message__actions-grid", visible: true
  end

  def reveal_reaction_picker
    find(".reaction-picker__btn").click
    rescue Capybara::ElementNotFound
      find(".reaction-picker__btn", visible: false).hover.click
    ensure
      assert_selector ".reaction-picker__grid", visible: true
  end

  # Keeps the page's cable from connecting again, while the rest of the page still reaches the server. Chrome can't do
  # it: neither request blocking nor an offline rule for the cable's URL stops a new WebSocket.
  def keep_cable_down
    with_cable_connection <<~JS
      connection.openWhenUp = connection.open
      connection.open = () => false
    JS
  end

  def let_cable_up
    with_cable_connection <<~JS
      connection.open = connection.openWhenUp
      connection.open()
    JS
  end

  private
    def with_cable_connection(script)
      evaluate_async_script <<~JS
        const done = arguments[0]
        import("@hotwired/turbo-rails").then(async ({ cable }) => {
          const { connection } = await cable.getConsumer()
          #{script}
          done()
        })
      JS
    end
end
