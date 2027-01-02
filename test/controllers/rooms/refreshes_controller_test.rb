require "test_helper"

class Rooms::RefreshesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "refresh removes the messages shown that are gone" do
    kept = rooms(:hq).messages.create!(creator: users(:jason), body: "Kept", client_message_id: "kept")
    deleted = rooms(:hq).messages.create!(creator: users(:jason), body: "Deleted", client_message_id: "deleted")
    elsewhere = rooms(:pets).messages.create!(creator: users(:jason), body: "Elsewhere", client_message_id: "elsewhere")
    deleted.destroy

    get room_refresh_url(rooms(:hq), format: :turbo_stream),
      params: { since: Time.current.to_fs(:epoch), shown: [ kept.id, deleted.id, elsewhere.id ].join(",") }

    assert_response :success
    assert_select "turbo-stream[action='remove']", count: 2
    assert_select "turbo-stream[action='remove'][target='#{dom_id(deleted)}']"
    assert_select "turbo-stream[action='remove'][target='#{dom_id(elsewhere)}']"
  end

  test "refresh removes nothing when the page doesn't say what it shows" do
    rooms(:hq).messages.create!(creator: users(:jason), body: "Deleted", client_message_id: "deleted").destroy

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: Time.current.to_fs(:epoch) }

    assert_response :success
    assert_select "turbo-stream[action='remove']", count: 0
  end

  test "refresh includes new messages since the last known" do
    travel_to 1.day.ago do
      @old_message = rooms(:hq).messages.create!(creator: users(:jason), body: "Old message", client_message_id: "old")
    end

    travel_to 1.minute.ago do
      @new_message = rooms(:hq).messages.create!(creator: users(:jason), body: "New message", client_message_id: "new")
      @old_message.touch
    end

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: 10.minutes.ago.to_fs(:epoch) }

    assert_response :success

    assert_select "turbo-stream[action='append']" do
      assert_select "#" + dom_id(@new_message)
      assert_select "template", count: 1
    end

    assert_select "turbo-stream[action='replace']" do
      assert_select "#" + dom_id(@old_message)
      assert_select "template", count: 1
    end
  end

  test "refresh answers not found for a room the user has left" do
    memberships(:david_hq).destroy

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: Time.current.to_fs(:epoch) }

    assert_response :not_found
  end

  test "refresh appends a whole page of new messages as all there is" do
    missed = post_messages(Message::PAGE_SIZE)

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: 10.minutes.ago.to_fs(:epoch) }

    assert_response :success
    assert_select "turbo-stream[action='append'][incomplete]", count: 0
    assert_select "turbo-stream[action='append'][target='#{dom_id(rooms(:hq), :messages)}']" do
      missed.each { |message| assert_select "#" + dom_id(message) }
    end
  end

  test "refresh says when more was posted than the page it appends" do
    missed = post_messages(Message::PAGE_SIZE + 5)

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: 10.minutes.ago.to_fs(:epoch) }

    assert_response :success
    assert_select "turbo-stream[action='append'][incomplete][target='#{dom_id(rooms(:hq), :messages)}']" do
      assert_select "[data-message-id]", count: Message::PAGE_SIZE
      missed.first(Message::PAGE_SIZE).each { |message| assert_select "#" + dom_id(message) }
    end
  end

  test "refresh replaces what changed before all the messages posted since" do
    boosted = travel_to(1.day.ago) { rooms(:hq).messages.create!(creator: users(:jason), body: "Boosted", client_message_id: "boosted") }
    post_messages(Message::PAGE_SIZE * 2)
    boosted.boosts.create!(booster: users(:jason), content: "👏")

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: 10.minutes.ago.to_fs(:epoch) }

    assert_response :success
    assert_select "turbo-stream[action='replace']", count: 1
    assert_select "turbo-stream[action='replace'][target='#{dom_id(boosted)}']", text: /👏/
  end

  test "refresh replaces what changed among the messages shown that were posted since" do
    post_messages(Message::PAGE_SIZE + 1)
    shown, hidden = %w[ shown hidden ].map { |id| rooms(:hq).messages.create!(creator: users(:david), body: id, client_message_id: id) }
    [ shown, hidden ].each { it.boosts.create!(booster: users(:jason), content: "👏") }

    get room_refresh_url(rooms(:hq), format: :turbo_stream), params: { since: 10.minutes.ago.to_fs(:epoch), shown: shown.id }

    assert_response :success
    assert_select "turbo-stream[action='replace']", count: 1
    assert_select "turbo-stream[action='replace'][target='#{dom_id(shown)}']", text: /👏/
  end

  private
    def post_messages(count)
      base = 5.minutes.ago

      count.times.map do |i|
        travel_to(base + i.seconds) do
          rooms(:hq).messages.create!(creator: users(:jason), body: "Missed #{i}", client_message_id: "missed-#{i}")
        end
      end
    end
end
