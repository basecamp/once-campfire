require "test_helper"

class Message::ReactionsTest < ActiveSupport::TestCase
  setup do
    @message = messages(:third)
  end

  test "identical boosts are grouped into one reaction, in the order each was first given" do
    @message.boosts.create! booster: users(:david), content: "👍", created_at: 3.minutes.ago
    @message.boosts.create! booster: users(:jason), content: "🎉", created_at: 2.minutes.ago
    @message.boosts.create! booster: users(:kevin), content: "👍", created_at: 1.minute.ago

    reactions = @message.reactions

    assert_equal [ "👍", "🎉" ], reactions.map(&:content)
    assert_equal [ 2, 1 ], reactions.map(&:count)
    assert_equal [ users(:david).id, users(:kevin).id ], reactions.first.booster_ids
  end

  test "a reaction counts each booster once" do
    2.times { @message.boosts.create! booster: users(:david), content: "👍" }

    assert_equal 1, @message.reactions.sole.count
  end

  test "a reaction describes who gave it" do
    @message.boosts.create! booster: users(:david), content: "👍"
    @message.boosts.create! booster: users(:jason), content: "👍"

    assert_equal "#{users(:david).name} and #{users(:jason).name} reacted with 👍", @message.reactions.sole.description
  end

  test "reactions use preloaded boosts without querying again" do
    @message.boosts.create! booster: users(:david), content: "👍"
    message = Message.with_boosts.find(@message.id)

    assert_no_queries { message.reactions }
  end

  test "toggling adds the booster's reaction" do
    assert_difference -> { @message.boosts.count }, +1 do
      @message.toggle_boost "👍", booster: users(:david)
    end

    assert_equal [ users(:david) ], @message.reactions.sole.boosters
  end

  test "toggling again takes the booster's reaction away and leaves other boosters' alone" do
    @message.boosts.create! booster: users(:jason), content: "👍"
    @message.toggle_boost "👍", booster: users(:david)

    assert_difference -> { @message.boosts.count }, -1 do
      @message.toggle_boost "👍", booster: users(:david)
    end

    assert_equal [ users(:jason) ], @message.reactions.sole.boosters
  end

  test "toggling takes away duplicate boosts of the same content at once" do
    2.times { @message.boosts.create! booster: users(:david), content: "👍" }

    @message.toggle_boost "👍", booster: users(:david)

    assert_empty @message.reload.reactions
  end

  test "toggling defaults to the current user" do
    Current.user = users(:kevin)

    @message.toggle_boost "🔥"

    assert_equal users(:kevin), @message.boosts.find_by(content: "🔥").booster
  end

  test "toggling with blank content does nothing" do
    assert_no_difference -> { @message.boosts.count } do
      assert_nil @message.toggle_boost(" ", booster: users(:david))
    end
  end
end
