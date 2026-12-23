require "test_helper"

class MessagesControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! "once.campfire.test"

    sign_in :david
    @room = rooms(:watercooler)
    @messages = @room.messages.ordered.to_a
  end

  test "index returns the last page by default" do
    get room_messages_url(@room)

    assert_response :success
    ensure_messages_present @messages.last
  end

  test "index returns a page before the specified message" do
    get room_messages_url(@room, before: @messages.third)

    assert_response :success
    ensure_messages_present @messages.first, @messages.second
    ensure_messages_not_present @messages.third, @messages.fourth, @messages.fifth
  end

  test "index returns a page after the specified message" do
    get room_messages_url(@room, after: @messages.third)

    assert_response :success
    ensure_messages_present @messages.fourth, @messages.fifth
    ensure_messages_not_present @messages.first, @messages.second, @messages.third
  end

  test "index returns no_content when there are no messages" do
    @room.messages.destroy_all

    get room_messages_url(@room)

    assert_response :no_content
  end

  test "get renders a single message belonging to the user" do
    message = @room.messages.where(creator: users(:david)).first

    get room_message_url(@room, message)

    assert_response :success
  end

  test "creating a message in a room that's gone says so in the composer, as not found" do
    @room.destroy!

    assert_no_difference -> { Message.count } do
      post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "Anyone?", client_message_id: 998 } }
    end

    assert_response :not_found
    assert_select "turbo-stream[action=replace][target=composer-frame] turbo-frame#composer-frame", text: /This room was deleted/
  end

  test "creating a message in a room that's gone answers a page to a request that doesn't ask for a stream" do
    @room.destroy!

    post room_messages_url(@room), params: { message: { body: "Anyone?", client_message_id: 997 } }, headers: { "Accept" => "*/*" }

    assert_response :not_found
    assert_equal "text/html", response.media_type
    assert_select "turbo-frame#composer-frame", text: /This room was deleted/
  end

  test "creating a message broadcasts the message to the room" do
    ContentFilters::TextMessagePresentationFilters.expects(:apply).once.with { |body| body.to_plain_text == "New one" }.returns(ActionText::Content.new("New one"))
    post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "<strong>New one</strong>", client_message_id: 999 } }

    assert_response :success
    assert_select "turbo-stream[action=append] .message__body", text: /New one/

    assert_rendered_turbo_stream_broadcast @room, :messages, action: "append", target: [ @room, :messages ] do
      assert_select ".message__body", text: /New one/
      assert_select ".message__options-btn", count: 1
      assert_select ".message__actions-menu", count: 0
    end
  end

  test "creating a message with a file broadcasts it with its own menu" do
    post room_messages_url(@room, format: :turbo_stream), params: { message: {
      attachment: fixture_file_upload("moon.jpg", "image/jpeg"), client_message_id: 999 } }

    assert_response :success
    message = Message.last
    assert_rendered_turbo_stream_broadcast @room, :messages, action: "append", target: [ @room, :messages ] do
      assert_select ".message__actions-menu[data-popup-target='menu']", count: 1
      assert_select ".quick-boosts form[action='#{message_boosts_path(message)}'][data-turbo-frame='#{dom_id(message, :boosting)}']", count: EmojiHelper::REACTIONS.size
      assert_select "a.message__boost-btn[href='#{new_message_boost_path(message)}'][data-turbo-frame='#{dom_id(message, :new_boost)}']"
      assert_select "a[title='Download'][href='#{rails_blob_path(message.attachment, disposition: "attachment", only_path: true)}']"
      assert_select "button[title='Share'][data-web-share-files-value='#{rails_blob_path(message.attachment, only_path: true)}'][data-web-share-title-value='moon.jpg']"
      assert_select "[title='Reply']", count: 0
      assert_copy_link_button room_at_message_url(@room, message, host: "once.campfire.test")
      assert_select "a.message__edit-btn[href='#{edit_room_message_path(@room, message)}'][data-turbo-frame='#{dom_id(message, :edit)}']"
    end
  end

  test "creating a message with a file over the size limit is refused" do
    with_max_attachment_size 10.kilobytes do
      assert_no_difference -> { Message.count } do
        post room_messages_url(@room, format: :turbo_stream), params: { message: {
          attachment: fixture_file_upload("moon.jpg", "image/jpeg"), client_message_id: 999 } }
      end
    end

    assert_response :unprocessable_content
    assert_equal "Attachment is larger than 10 KB", response.body
  end

  test "creating an audio message broadcasts it with the browser's player, its name and its duration" do
    post room_messages_url(@room, format: :turbo_stream), params: { message: {
      attachment: fixture_file_upload("tone.mp3", "audio/mpeg"), client_message_id: 999 } }

    assert_response :success
    message = Message.last
    assert_rendered_turbo_stream_broadcast @room, :messages, action: "append", target: [ @room, :messages ] do
      assert_select ".audio-player[data-controller='audio-player'][data-audio-player-name-value='tone.mp3']" do |players|
        assert_in_delta 2, players.first["data-audio-player-duration-value"].to_f, 0.1
        assert_select "audio[controls][preload='none'][src='#{rails_blob_path(message.attachment)}']"
      end
    end
  end

  test "message copy links preserve the request origin in the room's menu, broadcasts and regular reads" do
    [
      [ "once.campfire.test:38683", false, "http://once.campfire.test:38683" ],
      [ "once.campfire.test:8443", true, "https://once.campfire.test:8443" ],
      [ "once.campfire.test:80", false, "http://once.campfire.test" ],
      [ "once.campfire.test:443", true, "https://once.campfire.test" ]
    ].each_with_index do |(host, secure, origin), index|
      host! host
      https! secure

      get room_path(@room)
      assert_response :success
      text_message = @messages.last
      copy_link = message_menu_for(text_message).at_css(".btn[title='Copy link']")
      assert_equal "#{origin}/rooms/#{@room.id}/@#{text_message.id}", copy_link["data-copy-to-clipboard-content-value"]

      # A message with a file is the one that still carries its menu
      post room_messages_path(@room, format: :turbo_stream), params: { message: {
        attachment: fixture_file_upload("moon.jpg", "image/jpeg"), client_message_id: "request-origin-#{index}" } }
      assert_response :success
      message = Message.last
      expected_url = "#{origin}/rooms/#{@room.id}/@#{message.id}"

      assert_rendered_turbo_stream_broadcast @room, :messages, action: "append", target: [ @room, :messages ] do
        assert_copy_link_button expected_url
      end

      get room_message_path(@room, message)
      assert_response :success
      assert_copy_link_button expected_url
    end
  end

  test "creating a message with an image that can't be decoded broadcasts the message to the room" do
    webp = Vips::Image.new_from_file(file_fixture("moon.jpg").to_s).webpsave_buffer
    broken = Rack::Test::UploadedFile.new(StringIO.new(webp.byteslice(0, webp.bytesize / 2)), "image/webp", original_filename: "broken.webp")

    post room_messages_url(@room, format: :turbo_stream), params: { message: { attachment: broken, client_message_id: 999 } }

    assert_response :success
    assert_rendered_turbo_stream_broadcast @room, :messages, action: "append", target: [ @room, :messages ] do
      assert_select ".message__body a[href*='broken.webp']"
    end
  end

  test "creating a message broadcasts unread room to each member" do
    memberships(:david_watercooler).present # the poster is in the room

    @room.users.each do |member|
      assert_broadcasts UnreadRoomsChannel.stream_name_for(member.id), 1 do
        perform_enqueued_jobs only: Message::BroadcastUnreadRoomJob do
          post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "New one #{member.id}", client_message_id: member.id } }
        end
      end
    end
  end

  test "creating a message leaves the unread fanout to a job" do
    member = @room.users.excluding(users(:david)).first

    assert_no_broadcasts UnreadRoomsChannel.stream_name_for(member.id) do
      post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "New one", client_message_id: 999 } }
    end

    assert_enqueued_with job: Message::BroadcastUnreadRoomJob, args: [ Message.last ]
  end

  test "the unread fanout skips a member who has opened the room since" do
    membership = memberships(:jason_watercooler)

    post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "New one", client_message_id: 999 } }
    assert membership.reload.unread?

    membership.present
    membership.reload.disconnected

    assert_no_broadcasts UnreadRoomsChannel.stream_name_for(membership.user_id) do
      perform_enqueued_jobs only: Message::BroadcastUnreadRoomJob
    end
  end

  test "creating a message doesn't broadcast unread room to non-members" do
    outsiders = User.where.not(id: @room.users.map(&:id))
    assert outsiders.any?, "need someone outside the room for this test to mean anything"

    outsiders.each do |outsider|
      assert_no_broadcasts UnreadRoomsChannel.stream_name_for(outsider.id) do
        perform_enqueued_jobs only: Message::BroadcastUnreadRoomJob do
          post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "New one", client_message_id: 999 } }
        end
      end
    end
  end

  test "update updates a message belonging to the user" do
    message = @room.messages.where(creator: users(:david)).first

    Turbo::StreamsChannel.expects(:broadcast_replace_to).once
    put room_message_url(@room, message), params: { message: { body: "Updated body" } }

    assert_redirected_to room_message_url(@room, message)
    assert_equal "Updated body", message.reload.plain_text_body
  end

  test "admin updates a message belonging to another user" do
    message = @room.messages.where(creator: users(:jason)).first

    Turbo::StreamsChannel.expects(:broadcast_replace_to).once
    put room_message_url(@room, message), params: { message: { body: "Updated body" } }

    assert_redirected_to room_message_url(@room, message)
    assert_equal "Updated body", message.reload.plain_text_body
  end

  test "destroy destroys a message belonging to the user" do
    message = @room.messages.where(creator: users(:david)).first

    assert_difference -> { Message.count }, -1 do
      Turbo::StreamsChannel.expects(:broadcast_remove_to).once
      delete room_message_url(@room, message, format: :turbo_stream)
      assert_response :success
    end
  end

  test "admin destroy destroys a message belonging to another user" do
    assert users(:david).administrator?
    message = @room.messages.where(creator: users(:jason)).first

    assert_difference -> { Message.count }, -1 do
      Turbo::StreamsChannel.expects(:broadcast_remove_to).once
      delete room_message_url(@room, message, format: :turbo_stream)
      assert_response :success
    end
  end

  test "ensure non-admin can't update a message belonging to another user" do
    sign_in :jz
    assert_not users(:jz).administrator?

    room = rooms(:designers)
    message = room.messages.where(creator: users(:jason)).first

    put room_message_url(room, message), params: { message: { body: "Updated body" } }
    assert_response :forbidden
  end

  test "ensure non-admin can't destroy a message belonging to another user" do
    sign_in :jz
    assert_not users(:jz).administrator?

    room = rooms(:designers)
    message = room.messages.where(creator: users(:jason)).first

    delete room_message_url(room, message, format: :turbo_stream)
    assert_response :forbidden
  end

  test "mentioning a bot triggers a webhook" do
    WebMock.stub_request(:post, webhooks(:bender).url).to_return(status: 200)

    assert_enqueued_jobs 1, only: Bot::WebhookJob do
      post room_messages_url(@room, format: :turbo_stream), params: { message: {
        body: "<div>Hey #{mention_attachment_for(:bender)}</div>", client_message_id: 999 } }
    end
  end

  test "messages sharing a client_message_id render as distinct elements" do
    victim = @messages.last

    post room_messages_url(@room, format: :turbo_stream), params: { message: { body: "Collision", client_message_id: victim.client_message_id } }
    colliding = @room.messages.ordered.last
    assert_not_equal victim, colliding

    get room_messages_url(@room)

    ids = css_select(".message[data-message-id]").map { it["id"] }
    assert_equal ids.uniq, ids
    ensure_messages_present victim, colliding
  end

  private
    def ensure_messages_present(*messages, count: 1)
      messages.each do |message|
        assert_select "#" + dom_id(message), count:
      end
    end

    def ensure_messages_not_present(*messages)
      ensure_messages_present *messages, count: 0
    end

    def assert_copy_link_button(url)
      assert_select ".btn[title='Copy link'][data-copy-to-clipboard-content-value='#{url}']"
    end
end
