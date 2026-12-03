require "application_system_test_case"

class UsingCustomEmojiTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
  end

  test "picking a custom emoji after : puts it in the message" do
    join_room rooms(:designers)

    type_in_composer "Time to :camp"
    assert_selector ".lexxy-prompt-menu__item", count: 2
    assert_selector ".lexxy-prompt-menu__item:first-child", text: ":campfire:"
    composer_editor.send_keys :tab
    click_on "send"

    assert_selector ".message .message__body img.custom-emoji[alt=':campfire:']"
    assert_equal "Time to :campfire:", rooms(:designers).messages.last.plain_text_body.strip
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
end
