require "test_helper"

class WebhookTest < ActiveSupport::TestCase
  setup { stub_system_dns_resolution("198.51.100.7") }

  test "payload" do
    message = messages(:first)
    message_path = Rails.application.routes.url_helpers.room_at_message_path(message.room, message)
    bot_messages_path = Rails.application.routes.url_helpers.room_bot_messages_path(message.room, users(:bender).bot_key)
    bot_api_messages_path = Rails.application.routes.url_helpers.room_bot_api_messages_path(message.room)

    WebMock.stub_request(:post, webhooks(:bender).url).
      with(body: hash_including(
        user: { id: message.creator.id, name: message.creator.name },
        room: { id: message.room.id, name: message.room.name, path: bot_messages_path, api_path: bot_api_messages_path },
        message: { id: message.id, body: { html: "First post!", plain: "First post!" }, path: message_path },
      ))

    response = webhooks(:bender).deliver(messages(:first))
    assert_equal 200, response.code.to_i
  end

  test "delivery" do
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: "", headers: {})
    response = webhooks(:bender).deliver(messages(:first))
    assert_equal 200, response.code.to_i
  end

  test "delivery with OK text reply" do
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: "Hello back!", headers: { "Content-Type" => "text/plain" })
    response = webhooks(:bender).deliver(messages(:first))

    reply_message = Message.last
    assert_equal "Hello back!", reply_message.body.to_plain_text
  end

  test "delivery with a text reply that isn't UTF-8" do
    assert_reply "Déjà vu", body: "Déjà vu".encode("ISO-8859-1"), content_type: "text/plain; charset=iso-8859-1"
    assert_reply "了解", body: "了解".encode("Shift_JIS"), content_type: %(text/plain; charset="shift_jis")
  end

  test "delivery with a text reply that isn't UTF-8, and doesn't say what it is" do
    assert_reply "“Déjà vu”", body: "“Déjà vu”".encode("Windows-1252"), content_type: "text/plain"
    assert_reply "“Déjà vu”", body: "“Déjà vu”".encode("Windows-1252"), content_type: "text/plain; charset=unknown"
    assert_reply "—¹‰ð�B", body: "了解。".encode("Shift_JIS"), content_type: "text/plain"
  end

  test "delivery with a UTF-8 text reply that says it's something else" do
    assert_reply "Déjà vu", body: "Déjà vu", content_type: "text/plain; charset=iso-8859-1"
  end

  test "delivery with OK attachment reply" do
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: file_fixture("moon.jpg"), headers: { "Content-Type" => "image/jpeg" })
    response = webhooks(:bender).deliver(messages(:first))

    reply_message = Message.last
    assert reply_message.attachment.present?
  end

  test "delivery with an attachment reply over the size limit posts a failure instead, and stores no file" do
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: file_fixture("moon.jpg"), headers: { "Content-Type" => "image/jpeg" })

    with_max_attachment_size 10.kilobytes do
      assert_no_difference -> { ActiveStorage::Blob.count } do
        webhooks(:bender).deliver(messages(:first))
      end
    end

    reply = Message.last
    assert_equal users(:bender), reply.creator
    assert_equal "Failed to respond with a file larger than 10 KB", reply.plain_text_body
  end

  test "delivery with an empty text reply posts nothing" do
    assert_no_difference -> { Message.count } do
      WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: "", headers: { "Content-Type" => "text/html; charset=utf-8" })
      webhooks(:bender).deliver(messages(:first))
    end
  end

  test "delivery with a blank text reply posts nothing" do
    assert_no_difference -> { Message.count } do
      WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: " \r\n", headers: { "Content-Type" => "text/plain" })
      webhooks(:bender).deliver(messages(:first))
    end
  end

  test "delivery with an empty attachment reply posts nothing" do
    assert_no_difference %w[ Message.count ActiveStorage::Blob.count ] do
      WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: "", headers: { "Content-Type" => "image/jpeg" })
      webhooks(:bender).deliver(messages(:first))
    end
  end

  test "delivery with error reply" do
    assert_no_difference -> { Message.count } do
      WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 500, body: "<h1>Internal Error!</h1>", headers: { "Content-Type" => "text/html" })
      response = webhooks(:bender).deliver(messages(:first))
    end
  end

  test "delivery that times out" do
    Webhook.any_instance.stubs(:post).raises(Net::OpenTimeout)
    response = webhooks(:bender).deliver(messages(:first))

    reply_message = Message.last
    assert_equal "Failed to respond within 7 seconds", reply_message.body.to_plain_text
  end

  test "delivery to a bot that can't be reached" do
    [ Errno::ECONNREFUSED, SocketError, EOFError, OpenSSL::SSL::SSLError ].each do |error|
      Webhook.any_instance.stubs(:post).raises(error)

      assert_difference -> { Message.count }, +1, "#{error} must be answered" do
        webhooks(:bender).deliver(messages(:first))
      end
      assert_equal "Failed to respond", Message.last.body.to_plain_text
    end
  end

  test "delivery to a bot that can't be reached logs why" do
    Webhook.any_instance.stubs(:post).raises(Errno::ECONNREFUSED)
    Rails.logger.expects(:warn).with(regexp_matches(/Errno::ECONNREFUSED/))

    webhooks(:bender).deliver(messages(:first))
  end

  test "delivery to a bot on a private network" do
    stub_system_dns_resolution("10.0.0.5")
    request = WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200)

    with_outbound_policy Surfguard::Policy.default.deny("203.0.113.0/24") do
      webhooks(:bender).deliver(messages(:first))
    end

    assert_requested request
  end

  test "delivery to a bot on a network the deployment denies" do
    request = WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200)

    with_outbound_policy Surfguard::Policy.default.deny("203.0.113.0/24") do
      [ "203.0.113.9", "::ffff:203.0.113.9", "::203.0.113.9", "64:ff9b::203.0.113.9" ].each do |address|
        stub_system_dns_resolution(address)

        assert_difference -> { Message.count }, +1, "#{address} must be refused" do
          webhooks(:bender).deliver(messages(:first))
        end
        assert_equal "Failed to respond", Message.last.body.to_plain_text
      end
    end

    assert_not_requested request
  end

  test "delivery to a bot with an address on a network the deployment denies connects to another address" do
    stub_system_dns_resolution("203.0.113.9", "2001:db8::7", "198.51.100.7")
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200)
    Net::HTTP.any_instance.expects(:ipaddr=).with("198.51.100.7")

    with_outbound_policy Surfguard::Policy.default.deny("203.0.113.0/24") do
      webhooks(:bender).deliver(messages(:first))
    end
  end

  test "delivery to a bot on IPv6 loopback when the deployment denies 0.0.0.0/8" do
    stub_system_dns_resolution("::1")
    request = WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200)

    with_outbound_policy Surfguard::Policy.default.deny("0.0.0.0/8") do
      webhooks(:bender).deliver(messages(:first))
    end

    assert_requested request
  end

  test "delivery connects to the address that was checked" do
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200)
    Net::HTTP.any_instance.expects(:ipaddr=).with("198.51.100.7")

    webhooks(:bender).deliver(messages(:first))
  end

  test "delivery ignores proxies set in the environment" do
    assert_not webhooks(:bender).send(:http).proxy_from_env?
  end

  test "delivery to a bot whose host takes too long to resolve" do
    Addrinfo.stubs(:getaddrinfo).with { |hostname, port| hostname == "example.com" && port == 80 }.raises(IO::TimeoutError)
    webhooks(:bender).deliver(messages(:first))

    assert_equal "Failed to respond within 7 seconds", Message.last.body.to_plain_text
  end

  private
    def assert_reply(expected, body:, content_type:)
      WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200, body: body, headers: { "Content-Type" => content_type })
      webhooks(:bender).deliver(messages(:first))

      assert_equal expected, Message.last.plain_text_body
    end
end
