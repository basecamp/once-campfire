require "test_helper"

class Accounts::BotsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "index shows each room's commands with the key in the URL and with the key in a header" do
    bot = users(:bender)
    room = bot.rooms.without_directs.first

    get account_bots_url
    assert_response :ok
    assert_select "input[value=?]", "curl -d 'Hello!' #{room_bot_messages_url(room, bot.bot_key)}"
    assert_select "input[value=?]", "curl -H 'Authorization: Bearer #{bot.bot_key}' -d 'Hello!' #{room_bot_api_messages_url(room)}"
  end

  test "create" do
    get new_account_bot_url
    assert_response :ok

    post account_bots_url, params: { user: { name: "Bender's Friend" } }
    assert_redirected_to account_bots_url
    assert_equal "Bender's Friend", User.bot.last.name
  end

  test "create without a webhook URL" do
    assert_no_difference -> { Webhook.count } do
      post account_bots_url, params: { user: { name: "Bender's Friend", webhook_url: "" } }
    end

    assert_redirected_to account_bots_url
    assert_nil User.bot.last.webhook
  end

  test "update" do
    get edit_account_bot_url(users(:bender))
    assert_response :ok

    put account_bot_url(users(:bender)), params: { user: { name: "Bender's New Friend" } }
    assert_redirected_to account_bots_url
    assert_equal "Bender's New Friend", users(:bender).reload.name
  end

  test "create and update with an avatar over the pixel limit" do
    assert_no_difference -> { User.count } do
      post account_bots_url, params: { user: { name: "Bender's Friend", avatar: fixture_file_upload("oversized.png", "image/png") } }
    end
    assert_redirected_to new_account_bot_url
    assert_equal "Avatar is too large or can't be read", flash[:alert]

    put account_bot_url(users(:bender)), params: { user: { avatar: fixture_file_upload("oversized.png", "image/png") } }
    assert_redirected_to edit_account_bot_url(users(:bender))
    assert_equal "Avatar is too large or can't be read", flash[:alert]
    assert_not users(:bender).reload.avatar.attached?
  end

  test "destroy" do
    assert_difference -> { User.active_bots.count }, -1 do
      delete account_bot_url(users(:bender))
    end

    assert users(:bender).reload.deactivated?
  end

  test "remove webhook" do
    assert_difference -> { Webhook.count }, -1 do
      put account_bot_url(users(:bender)), params: { user: { name: "Bender's New Friend", webhook_url: "" } }
      assert_redirected_to account_bots_url
    end
  end
end
