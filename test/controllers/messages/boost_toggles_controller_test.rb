require "test_helper"

class Messages::BoostTogglesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
    @message = messages(:third)
  end

  test "create adds a reaction and broadcasts the message's reactions to the room" do
    assert_turbo_stream_broadcasts [ @message.room, :messages ], count: 1 do
      assert_difference -> { @message.boosts.where(booster: users(:david), content: "👍").count }, +1 do
        post message_boost_toggle_url(@message), params: { boost: { content: "👍" } }
      end
    end

    assert_redirected_to message_boosts_url(@message)
  end

  test "create again takes the reaction away" do
    @message.boosts.create! booster: users(:david), content: "👍"

    assert_turbo_stream_broadcasts [ @message.room, :messages ], count: 1 do
      assert_difference -> { @message.boosts.count }, -1 do
        post message_boost_toggle_url(@message), params: { boost: { content: "👍" } }
      end
    end

    assert_redirected_to message_boosts_url(@message)
  end

  test "create leaves other people's reactions alone" do
    @message.boosts.create! booster: users(:jason), content: "👍"

    post message_boost_toggle_url(@message), params: { boost: { content: "👍" } }

    assert_equal [ users(:jason), users(:david) ].sort_by(&:id), @message.boosts.where(content: "👍").map(&:booster).sort_by(&:id)
  end

  test "the broadcast replaces the message's reactions with grouped pills" do
    @message.boosts.create! booster: users(:jason), content: "👍"

    post message_boost_toggle_url(@message), params: { boost: { content: "👍" } }

    broadcast = capture_turbo_stream_broadcasts([ @message.room, :messages ]).sole
    assert_equal "update", broadcast["action"]
    assert_equal dom_id(@message, :boosts), broadcast["target"]

    pill = broadcast.at_css(".reaction")
    assert_equal "👍", pill.at_css(".reaction__content").text
    assert_equal "2", pill.at_css(".reaction__count").text
    assert_equal [ users(:jason).id, users(:david).id ].sort, pill["data-booster-ids"].split.map(&:to_i).sort
  end

  test "create can't react to a message in a room the user can't reach" do
    message = messages(:fourth)
    message.room.memberships.revoke_from(users(:david))

    assert_raises ActiveRecord::RecordNotFound do
      post message_boost_toggle_url(message), params: { boost: { content: "👍" } }
    end

    assert_empty message.boosts.where(booster: users(:david))
  end
end
