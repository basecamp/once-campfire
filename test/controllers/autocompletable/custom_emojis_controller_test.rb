require "test_helper"

class Autocompletable::CustomEmojisControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
  end

  test "index lists each emoji as a prompt item that inserts its shortcode" do
    get autocompletable_custom_emojis_url

    assert_response :success
    assert_select "lexxy-prompt-item[search=campfire]" do
      assert_select "template[type=menu]"
      assert_select "template[type=editor]", text: ":campfire:"
    end
  end

  test "index filters by name, with names that start with the filter first" do
    get autocompletable_custom_emojis_url(filter: "CAMP")

    assert_equal %w[ campfire basecamp ], css_select("lexxy-prompt-item").map { it["search"] }
  end
end
