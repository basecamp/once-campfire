require "test_helper"

class Import::Slack::TextTest < ActiveSupport::TestCase
  setup do
    @people = { "U01" => users(:jason) }
    @channels = { "C02" => "design" }
  end

  test "formatting" do
    assert_equal "<p><strong>bold</strong> <em>italic</em> <s>struck</s> <code>a &lt; b</code> 🎉 :partyparrot:</p>",
      html("*bold* _italic_ ~struck~ `a &lt; b` :tada: :partyparrot:")
    assert_equal "<p>snake_case_names and 2*3*4</p>", html("snake_case_names and 2*3*4")
    assert_equal "<p>one<br>two<br><br>three</p>", html("one\ntwo\n\nthree")
  end

  test "tokens" do
    assert_equal "<p>#{mention(users(:jason))} in #design, #design and #general for @here</p>",
      html("<@U01> in <#C02>, <#C02|> and <#C03|general> for <!here>")
    assert_equal %(<p><a href="https://example.com/?a=1&amp;b=2">the plan</a> and <a href="mailto:jz@example.com">jz@example.com</a></p>),
      html("<https://example.com/?a=1&amp;b=2|the plan> and <mailto:jz@example.com|jz@example.com>")
  end

  test "code inside a link's label" do
    assert_equal %(<p><a href="https://example.com/"><code>x</code></a></p>), html("<https://example.com/|`x`>")
  end

  test "emoji inside a link's label" do
    assert_equal %(<p><a href="https://example.com/">✅ Passed</a></p>), html("<https://example.com/|:white_check_mark: Passed>")
  end

  test "quotes" do
    assert_equal "<blockquote>one</blockquote><p>two</p>", html("&gt; one\ntwo")
    assert_equal "<p>before</p><blockquote>one<br>two</blockquote>", html("before\n&gt;&gt;&gt; one\ntwo")
  end

  test "code blocks keep link addresses" do
    assert_equal "<pre>curl https://example.com\n  -d 1</pre>", html("```curl <https://example.com|example.com>\n  -d 1```")
  end

  test "brackets Slack didn't escape stay text" do
    assert_equal "<p>&lt;img src=x onerror=alert(1)</p>", html("<img src=x onerror=alert(1)")
  end

  private
    def html(text)
      Import::Slack::Text.new(text, people: @people, channels: @channels).to_html
    end

    def mention(user)
      ActionText::Attachment.from_attachable(user).to_html
    end
end
