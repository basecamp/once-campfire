# Turns Slack's mrkdwn into HTML. Slack escapes &, < and > in message text, and writes mentions, channels and links
# as <...> tokens: <@U123>, <#C123|general>, <!here>, <https://example.com|a link>.
class Import::Slack::Text
  TOKEN = /<([^<>\n]+)>/
  CODE_BLOCK = /```(.*?)```/m
  INLINE_CODE = /`([^`\n]+)`/
  EMOJI = /:([a-z0-9_+'-]+(?:::skin-tone-\d)?):/
  STYLES = { "*" => "strong", "_" => "em", "~" => "s" }

  def initialize(text, people:)
    @text = text.to_s
    @people = people
  end

  def to_html
    @text.split(CODE_BLOCK).map.with_index do |part, index|
      index.odd? ? "<pre>#{plain_tokens(part.strip)}</pre>" : paragraphs(part)
    end.join
  end

  private
    def paragraphs(text)
      text.strip.lines(chomp: true).slice_when { |a, b| quote?(a) != quote?(b) }.map do |lines|
        if quote?(lines.first)
          "<blockquote>#{lines.map { inline(it.delete_prefix("&gt;").strip) }.join("<br>")}</blockquote>"
        else
          "<p>#{lines.map { inline(it) }.join("<br>")}</p>"
        end
      end.join
    end

    def quote?(line)
      line.start_with?("&gt;")
    end

    def inline(line)
      fragments = []
      protect = ->(html) { fragments << html; "\u0000#{fragments.size - 1}\u0000" }

      line = line.gsub(INLINE_CODE) { protect.("<code>#{plain_tokens($1)}</code>") }
      line = line.gsub(TOKEN) { protect.(token($1)) }
      line = STYLES.reduce(line) do |styled, (marker, tag)|
        m = Regexp.escape(marker)
        styled.gsub(/(?<![[:alnum:]#{m}])#{m}(?=\S)([^#{m}\n]*?\S)#{m}(?![[:alnum:]#{m}])/) { "<#{tag}>#{$1}</#{tag}>" }
      end
      line = line.gsub(EMOJI) { Import::Emoji.for($1) || $& }

      line.gsub(/\u0000(\d+)\u0000/) { fragments[$1.to_i] }
    end

    def token(content)
      case content
      when /\A@([UW]\w+)/
        mention($1, content)
      when /\A#\w+\|(.+)\z/
        "##{$1}"
      when /\A!(here|channel|everyone)\b/
        "@#{$1}"
      when /\A!\w+\^[^|]*\|(.+)\z/
        $1
      else
        link(*content.split("|", 2))
      end
    end

    def mention(id, content)
      if user = @people[id]
        ActionText::Attachment.from_attachable(user).to_html
      else
        "@#{content.split("|", 2).second || id}"
      end
    end

    def link(url, label = nil)
      if url.match?(/\A(https?|mailto):/i)
        url = CGI.unescapeHTML(url)
        ApplicationController.helpers.tag.a(label ? CGI.unescapeHTML(label) : url.delete_prefix("mailto:"), href: url)
      else
        label || url
      end
    end

    def plain_tokens(text)
      text.gsub(TOKEN) { $1.split("|").last }
    end
end
