require "application_system_test_case"

class BoostingMessagesTest < ApplicationSystemTestCase
  setup do
    sign_in "kevin@37signals.com"
    join_room rooms(:designers)
  end

  test "reacting from the picker" do
    within_message messages(:third) do
      reveal_reaction_picker
      find(".reaction-picker__emoji[data-emoji='👍']").click

      assert_reaction "👍", count: 1, mine: true
    end
  end

  test "identical reactions are grouped, and highlighted only for the people who gave them" do
    within_message messages(:third) do
      reveal_reaction_picker
      find(".reaction-picker__emoji[data-emoji='🎉']").click
      assert_reaction "🎉", count: 1, mine: true
    end

    using_session("David") do
      sign_in "david@37signals.com"
      join_room rooms(:designers)

      within_message messages(:third) do
        assert_reaction "🎉", count: 1, mine: false
        click_reaction "🎉"
        assert_reaction "🎉", count: 2, mine: true
      end
    end

    within_message messages(:third) do
      assert_reaction "🎉", count: 2, mine: true
    end
  end

  test "clicking my own reaction takes it away" do
    using_session("David") do
      sign_in "david@37signals.com"
      join_room rooms(:designers)

      within_message messages(:first) do
        assert_reaction "Hello", count: 1, mine: true
        click_reaction "Hello"
        assert_no_selector ".reaction"
      end
    end
  end

  test "boosting a message with any text" do
    within_message messages(:third) do
      fill_in_boost_input "Good morning"
      click_button "Add", exact: true
      assert_reaction "Good morning", count: 1, mine: true
    end
  end

  test "message update preserves the input state" do
    within_message messages(:third) do
      assert_message_text "Third time's a charm."
      fill_in_boost_input "Hey!"
    end

    using_session("JZ") do
      sign_in "jz@37signals.com"
      join_room rooms(:designers)

      within_message messages(:third) do
        reveal_message_actions
        find(".message__edit-btn").click

        fill_in_rich_text_area "message_body", with: "Redacted!"
        click_on "Save", exact: true
      end
    end

    within_message messages(:third) do
      assert_message_text "Redacted!"
      assert_boost_input_value "Hey!"
    end
  end

  test "boost by another user preserves the input state" do
    within_message messages(:third) do
      assert_message_text "Third time's a charm."
      fill_in_boost_input "Hey!"
    end

    using_session("David") do
      sign_in "david@37signals.com"
      join_room rooms(:designers)

      within_message messages(:third) do
        fill_in_boost_input "Morning"
        click_button "Add", exact: true
        assert_reaction "Morning", count: 1, mine: true
      end
    end

    perform_enqueued_jobs

    within_message messages(:third) do
      assert_reaction "Morning", count: 1, mine: false
      assert_boost_input_value "Hey!"
    end
  end

  private
    def fill_in_boost_input(text)
      reveal_reaction_picker
      click_on "Something else…"
      fill_in "boost[content]", with: text
    end

    def click_reaction(content)
      find(".reaction", text: content).find("button").click
    end

    def assert_boost_input_value(text)
      assert page.has_field? "boost[content]", with: text
    end

    def assert_reaction(content, count:, mine:)
      assert_selector ".reaction#{mine ? ".reaction--mine" : ":not(.reaction--mine)"}", text: /#{Regexp.escape(content)}\s*#{count}/
    end
end
