require "application_system_test_case"

class UsingCustomEmojiTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
  end

  test "picking a custom emoji after : shows it in the composer and the message" do
    join_room rooms(:designers)

    type_in_composer "Time to :camp"
    assert_selector ".lexxy-prompt-menu__item", count: 2
    assert_selector ".lexxy-prompt-menu__item:first-child", text: ":campfire:"
    composer_editor.send_keys :tab
    find("lexxy-editor img.custom-emoji").click
    assert_selector "lexxy-editor img.custom-emoji[alt=':campfire:']"
    click_on "send"

    assert_selector ".message .message__body img.custom-emoji[alt=':campfire:']"
    assert_equal "Time to :campfire:", rooms(:designers).messages.last.plain_text_body.strip
  end

  test "picking a custom emoji after : in a boost" do
    join_room rooms(:designers)

    within_message messages(:third) do
      reveal_message_actions
      click_on "New boost"
      fill_in "boost[content]", with: "Yes :wri"
      assert_selector ".lexxy-prompt-menu__item", count: 1, text: ":writebook:"
      option = find("[role=option][aria-selected=true]", text: ":writebook:")
      assert_selector "input[name='boost[content]'][aria-expanded=true][aria-activedescendant='#{option[:id]}']"
      find_field("boost[content]").send_keys :enter
      assert_field "boost[content]", with: "Yes :writebook:"
      assert_selector "input[name='boost[content]'][aria-expanded=false]:not([aria-activedescendant])"

      click_on "Submit"
      assert_selector ".boost img.custom-emoji[alt=':writebook:']"
    end
  end

  test "clicking a custom emoji in a boost, and closing the menu with escape" do
    join_room rooms(:designers)

    within_message messages(:third) do
      reveal_message_actions
      click_on "New boost"
      fill_in "boost[content]", with: ":ca"
      find(".lexxy-prompt-menu__item", text: ":campfire:").click
      assert_field "boost[content]", with: ":campfire:"
      assert_no_selector ".lexxy-prompt-menu__item"

      find_field("boost[content]").send_keys " :"
      assert_selector ".lexxy-prompt-menu__item", minimum: 2
      find_field("boost[content]").send_keys :escape
      assert_no_selector ".lexxy-prompt-menu__item"
      assert_field "boost[content]", with: ":campfire: :"
    end
  end

  test "adding a custom emoji and removing it" do
    visit account_custom_emojis_url

    find_field("custom_emoji[image]", visible: :all).set(file_fixture("campfire.png"))
    fill_in "custom_emoji[name]", with: "wave"
    click_on "Add emoji"
    assert_selector "img.custom-emoji[alt=':wave:']"

    find(".custom-emoji__sticker", text: ":wave:").hover
    accept_confirm { click_on "Remove :wave:" }
    assert_no_selector "img.custom-emoji[alt=':wave:']"
    assert_selector "img.custom-emoji[alt=':campfire:']"
  end

  test "an image that's too large is refused before it's sent" do
    visit account_custom_emojis_url

    find_field("custom_emoji[image]", visible: :all).set(file_fixture("black_hole.jpg"))
    assert_text "Use an image smaller than 128 KB"

    fill_in "custom_emoji[name]", with: "black_hole"
    assert_no_difference -> { CustomEmoji.count } do
      click_on "Add emoji"
      assert_text "Use an image smaller than 128 KB"
    end
  end

  test "the picked image stays when the name is taken" do
    visit account_custom_emojis_url

    find_field("custom_emoji[image]", visible: :all).set(file_fixture("moon.jpg"))
    fill_in "custom_emoji[name]", with: "campfire"
    click_on "Add emoji"

    assert_text "That name is taken"
    assert_selector ".custom-emoji__preview img[src^='blob:']"

    fill_in "custom_emoji[name]", with: "moon"
    click_on "Add emoji"
    assert_selector "img.custom-emoji[alt=':moon:']"
  end
end
