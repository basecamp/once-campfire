require "test_helper"

class Accounts::CustomEmojisControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
  end

  test "index lists the emoji and offers to add one" do
    get account_custom_emojis_url

    assert_response :success
    assert_select "img.custom-emoji[alt=':campfire:']"
    assert_select "form[action='#{account_custom_emojis_path}'] input[type=file][name='custom_emoji[image]']"
  end

  test "anyone can add an emoji" do
    assert_difference -> { CustomEmoji.count }, +1 do
      post account_custom_emojis_url, params: { custom_emoji: { name: ":Wave:", image: fixture_file_upload("campfire.png", "image/png") } }
    end

    assert_redirected_to account_custom_emojis_url
    assert_equal users(:kevin), CustomEmoji.find_by!(name: "wave").creator
  end

  test "an emoji that can't be saved says why" do
    assert_no_difference -> { CustomEmoji.count } do
      post account_custom_emojis_url, params: { custom_emoji: { name: "campfire", image: fixture_file_upload("campfire.png", "image/png") } }
    end

    assert_response :unprocessable_content
    assert_select "#custom_emoji_errors [role=alert]:not([hidden])", count: 1, text: /That name is taken/
  end

  test "an emoji that can't be saved answers a form submission with just the errors, so the picked image stays" do
    post account_custom_emojis_url, params: { custom_emoji: { name: "no spaces", image: fixture_file_upload("campfire.png", "image/png") } },
      headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :unprocessable_content
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_select "turbo-stream[action=replace][target=custom_emoji_errors]" do
      assert_select "template [role=alert]:not([hidden])", count: 1, text: /Use up to 32 letters, numbers/
    end
  end

  test "only admins add emoji when the account says so" do
    accounts(:signal).update!(settings: { restrict_custom_emoji_to_administrators: true })

    get account_custom_emojis_url
    assert_select "form[action='#{account_custom_emojis_path}']", count: 0

    assert_no_difference -> { CustomEmoji.count } do
      post account_custom_emojis_url, params: { custom_emoji: { name: "wave", image: fixture_file_upload("campfire.png", "image/png") } }
    end
    assert_response :forbidden

    sign_in :david
    assert_difference -> { CustomEmoji.count }, +1 do
      post account_custom_emojis_url, params: { custom_emoji: { name: "wave", image: fixture_file_upload("campfire.png", "image/png") } }
    end
  end

  test "people remove their own emoji, and admins remove any" do
    wave = CustomEmoji.create!(name: "wave", image: fixture_file_upload("campfire.png", "image/png"), creator: users(:kevin))

    delete account_custom_emoji_url(custom_emojis(:campfire))
    assert_response :forbidden

    assert_difference -> { CustomEmoji.count }, -1 do
      delete account_custom_emoji_url(wave)
    end
    assert_redirected_to account_custom_emojis_url

    sign_in :david
    assert_difference -> { CustomEmoji.count }, -1 do
      delete account_custom_emoji_url(custom_emojis(:campfire))
    end
  end
end
