require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  test "connects with valid user_id cookie" do
    cookies.signed[:session_token] = sessions(:david_safari).token

    connect

    assert_equal users(:david), connection.current_user
  end

  test "rejects connection with missing user_id cookie" do
    assert_reject_connection { connect }
  end

  test "rejects connection with invalid user_id cookie" do
    cookies.signed[:session_token] = -1

    assert_reject_connection { connect }
  end

  test "rejects connection when the session outlived its user's ban" do
    session = users(:kevin).sessions.create!(user_agent: "This device", ip_address: "127.0.0.1")
    users(:kevin).banned!
    cookies.signed[:session_token] = session.token

    assert_reject_connection { connect }
  end

  test "rejects connection when the session outlived its user's deactivation" do
    session = users(:kevin).sessions.create!(user_agent: "This device", ip_address: "127.0.0.1")
    users(:kevin).deactivated!
    cookies.signed[:session_token] = session.token

    assert_reject_connection { connect }
  end

  test "closes if its session ends before the internal disconnect channel is subscribed" do
    cookies.signed[:session_token] = sessions(:david_safari).token
    connect
    sessions(:david_safari).destroy

    connection.send(:subscribe_to_internal_channel)

    assert socket.closed
    assert_equal "disconnect", socket.transmissions.last[:type]
    assert socket.transmissions.last[:reconnect]
  end

  test "closes if its user is banned before the internal disconnect channel is subscribed" do
    cookies.signed[:session_token] = users(:kevin).sessions.create!(user_agent: "This device", ip_address: "127.0.0.1").token
    connect
    users(:kevin).banned!

    connection.send(:subscribe_to_internal_channel)

    assert socket.closed
    assert_equal "disconnect", socket.transmissions.last[:type]
  end

  test "stays open when its session remains active when subscribing to the internal channel" do
    cookies.signed[:session_token] = sessions(:david_safari).token
    connect

    connection.send(:subscribe_to_internal_channel)

    assert_not socket.closed
  end

  test "a rejected connection's heartbeat doesn't fail" do
    request = ActionCable::Connection::TestSocket.build_request(ActionCable.server.config.mount_path || "/cable", cookies: cookies)
    rejected = ApplicationCable::Connection.new \
      ActionCable::Connection::TestServer.new(ActionCable.server), ActionCable::Connection::TestSocket.new(request)
    rejected.handle_open

    assert_nothing_raised { rejected.beat }
  end
end
