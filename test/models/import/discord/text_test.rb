require "test_helper"

class Import::Discord::TextTest < ActiveSupport::TestCase
  test "formatting" do
    assert_equal "<p><strong>bold</strong> <em>italic</em> <em>also</em> <u>under</u> <s>struck</s> spoiler <code>a &lt; b</code></p>",
      html("**bold** *italic* _also_ __under__ ~~struck~~ ||spoiler|| `a < b`")
    assert_equal "<p>snake_case_names and &lt;b&gt;not bold&lt;/b&gt;</p>", html("snake_case_names and <b>not bold</b>")
  end

  test "links, addresses and custom emoji" do
    assert_equal %(<p><a href="https://example.com/a_b_c">the docs</a> at https://example.com/x_y_z :partyparrot:</p>),
      html("[the docs](https://example.com/a_b_c) at https://example.com/x_y_z <a:partyparrot:900>")
  end

  test "code inside a link's label" do
    assert_equal %(<p><a href="https://example.com/"><code>x</code></a></p>), html("[`x`](https://example.com/)")
  end

  test "brackets and styles in a link's label, and parentheses in its address" do
    assert_equal %(<p><a href="https://example.com/Ruby_(language)">[docs] <strong>Ruby</strong> :partyparrot:</a> and <a href="https://example.com/2">two</a></p>),
      html("[[docs] **Ruby** <:partyparrot:900>](https://example.com/Ruby_(language)) and [two](https://example.com/2)")
    assert_equal %(<p><a href="https://example.com/a\(b">unclosed</a></p>), html("[unclosed](https://example.com/a(b)")
  end

  test "mentions match whole names, longest first" do
    al, alice = users(:jason), users(:david)

    assert_equal "<p>#{mention(alice)} and #{mention(al)}, not @Alberta</p>",
      html("@Alice and @Al, not @Alberta", mentions: { "Al" => al, "Alice" => alice })
  end

  test "quotes and code blocks" do
    assert_equal "<blockquote>one</blockquote><p>two</p>", html("> one\ntwo")
    assert_equal "<p>before</p><blockquote>one<br>two</blockquote>", html("before\n>>> one\ntwo")
    assert_equal "<pre>puts 1 &lt; 2</pre>", html("```ruby\nputs 1 < 2\n```")
  end

  private
    def html(content, mentions: {})
      Import::Discord::Text.new(content, mentions: mentions).to_html
    end

    def mention(user)
      ActionText::Attachment.from_attachable(user).to_html
    end
end
