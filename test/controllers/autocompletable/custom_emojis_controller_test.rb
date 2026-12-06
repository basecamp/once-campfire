require "test_helper"

class Autocompletable::CustomEmojisControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
  end

  test "index lists each emoji as a prompt item that inserts the emoji in the editor and its shortcode in text" do
    get autocompletable_custom_emojis_url

    assert_response :success
    assert_select "lexxy-prompt-item[search=campfire][sgid=?]", custom_emojis(:campfire).attachable_sgid do
      assert_select "template[type=editor]" do |editor|
        assert_match %r{<img[^>]+alt=":campfire:"}, editor.inner_html
      end
      assert_select "template[type=text]", text: ":campfire:"
    end
  end

  test "index lists at most 20 emoji" do
    20.times { |index| CustomEmoji.create!(name: "wave#{index}", image: fixture_file_upload("campfire.png", "image/png")) }

    get autocompletable_custom_emojis_url

    assert_equal 20, css_select("lexxy-prompt-item").size
  end

  test "index filters by name, with names that start with the filter first" do
    get autocompletable_custom_emojis_url(filter: "CAMP")

    assert_equal %w[ campfire basecamp ], css_select("lexxy-prompt-item").map { it["search"] }
  end
end
