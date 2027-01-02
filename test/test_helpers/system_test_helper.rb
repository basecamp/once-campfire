module SystemTestHelper
  def sign_in(email_address, password = "secret123456")
    visit root_url

    fill_in "email_address", with: email_address
    fill_in "password", with: password

    click_on "log_in"
    assert_selector "a.btn", text: "Designers"
  end

  def wait_for_cable_connection
    assert_selector :turbo_cable_stream_source, connected: true, count: 3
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
    assert_selector ".rooms a", class: "!unread", text: "#{room.name}", wait: 5
  end

  def assert_room_unread(room)
    assert_selector ".rooms a", class: "unread", text: "#{room.name}", wait: 5
  end

  def reveal_message_actions
    find(".message__options-btn").click
    rescue Capybara::ElementNotFound
      find(".message__options-btn", visible: false).hover.click
    ensure
      assert_selector ".message__boost-btn", visible: true
  end

  def fail_requests_to(path, times: 1_000)
    execute_script <<~JS, path, times
      const fetch = window.fetch
      let [ path, times ] = arguments
      window.letRequestsThrough = () => window.fetch = fetch
      window.fetch = (url, options) => String(url).includes(path) && times-- > 0 ? Promise.resolve(new Response("", { status: 502 })) : fetch(url, options)
    JS
  end

  def let_requests_through
    execute_script "letRequestsThrough()"
  end

  # The next request to the path is answered, but the page gets the answer only after the block
  def hold_answer_to(path)
    execute_script <<~JS, path
      const path = arguments[0], fetch = window.fetch
      const released = new Promise((resolve) => window.releaseAnswer = resolve)
      window.answerHeld = false
      window.fetch = async (url, options) => {
        const answer = await fetch(url, options)
        if (!window.answerHeld && String(url).includes(path)) {
          window.answerHeld = true
          await released
        }
        return answer
      }
    JS
    yield
    execute_script "releaseAnswer()"
  end

  def assert_answer_held
    assert page.document.synchronize(10, errors: [ Capybara::ElementNotFound ]) { evaluate_script("answerHeld") || raise(Capybara::ElementNotFound, "nothing was asked") }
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
