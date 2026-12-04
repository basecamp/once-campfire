require "test_helper"

class CustomEmojisHelperTest < ActionView::TestCase
  test "shortcodes in text become their images" do
    html = with_custom_emoji("<p>Let's :campfire: tonight</p>")

    assert_dom_equal %(<p>Let's #{custom_emoji_tag(custom_emojis(:campfire))} tonight</p>), html
    assert_predicate html, :html_safe?
  end

  test "a shortcode on its own, as in a boost" do
    assert_dom_equal custom_emoji_tag(custom_emojis(:campfire)), with_custom_emoji(ERB::Util.h(":campfire:"))
  end

  test "unknown shortcodes and shortcodes in code stay as they are" do
    html = "<p>:nope: and <code>:campfire:</code></p><pre>:campfire:</pre>"

    assert_dom_equal html, with_custom_emoji(html)
  end

  test "text is escaped, never turned into markup" do
    assert_dom_equal "<p>&lt;b&gt; #{custom_emoji_tag(custom_emojis(:campfire))}</p>", with_custom_emoji("<p>&lt;b&gt; :campfire:</p>")
  end

  test "text made only of emoji, custom or not" do
    assert only_emoji?(":campfire:")
    assert only_emoji?(":campfire: 🎉")
    assert only_emoji?("🎉")
    assert_not only_emoji?(":campfire: time")
    assert_not only_emoji?(":nope:")
    assert_not only_emoji?("")
  end
end
