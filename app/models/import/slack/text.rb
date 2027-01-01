# Turns Slack's mrkdwn into HTML. Slack escapes &, < and > in message text, and writes mentions, channels and links
# as <...> tokens: <@U123>, <#C123|general>, <!here>, <https://example.com|a link>.
class Import::Slack::Text
  TOKEN = /<([^<>\n]+)>/
  CODE_BLOCK = /```(.*?)```/m
  INLINE_CODE = /`([^`\n]+)`/
  EMOJI = /:([a-z0-9_+'-]+(?:::skin-tone-\d)?):/
  STYLES = { "*" => "strong", "_" => "em", "~" => "s" }
  QUOTE = "&gt;"
  QUOTE_REST = "&gt;&gt;&gt;"

  # Plain text has emoji but no styles, so what would style it is written as HTML entities, which are left alone
  def self.literal(text)
    text.to_s.gsub(/#{EMOJI}|#{QUOTE}|[*_~`<]/) { $1 ? $& : "&##{CGI.unescapeHTML($&).ord};" }
  end

  def initialize(text, people:, channels: {})
    @text = text.to_s
    @people = people
    @channels = channels
  end

  def to_html
    @text.split(CODE_BLOCK).each_with_index.map do |part, index|
      if index.odd?
        "<pre>#{code(part.strip)}</pre>"
      else
        paragraphs(part)
      end
    end.join
  end

  private
    def paragraphs(text)
      lines_with_quotes(text.strip).slice_when { |a, b| a.first != b.first }.map do |group|
        if group.first.first
          "<blockquote>#{group.map { inline(it.last) }.join("<br>")}</blockquote>"
        else
          "<p>#{group.map { inline(it.last) }.join("<br>")}</p>"
        end
      end.join
    end

    # Pairs each line with whether it's quoted. A line starting >>> quotes it and every line after it.
    def lines_with_quotes(text)
      quoting_rest = false

      text.lines(chomp: true).map do |line|
        if line.start_with?(QUOTE_REST)
          quoting_rest = true
          [ true, line.delete_prefix(QUOTE_REST).strip ]
        elsif quoting_rest
          [ true, line ]
        elsif line.start_with?(QUOTE)
          [ true, line.delete_prefix(QUOTE).strip ]
        else
          [ false, line ]
        end
      end
    end

    def inline(line)
      fragments = []
      protect = ->(html) { fragments << html; "\u0000#{fragments.size - 1}\u0000" }

      line = line.gsub(INLINE_CODE) { protect.("<code>#{code($1)}</code>") }
      line = line.gsub(TOKEN) { protect.(token($1)) }
      line = escape_stray_brackets(line)
      line = STYLES.reduce(line) do |styled, (marker, tag)|
        m = Regexp.escape(marker)
        styled.gsub(/(?<![[:alnum:]#{m}])#{m}(?=\S)([^#{m}\n]*?\S)#{m}(?![[:alnum:]#{m}])/) { "<#{tag}>#{$1}</#{tag}>" }
      end
      line = line.gsub(EMOJI) { Import::Emoji.for($1) || $& }

      restore(line, fragments)
    end

    def token(content)
      case content
      when /\A@([UW]\w+)/
        ActionText::Attachment.from_attachable(@people[$1]).to_html
      when /\A#(\w+)(?:\|(.*))?\z/
        "##{$2.presence || @channels.fetch($1, $1)}"
      when /\A!(here|channel|everyone)\b/
        "@#{$1}"
      when /\A!\w+\^[^|]*\|(.+)\z/
        $1
      else
        link(*content.split("|", 2))
      end
    end

    def link(url, label = nil)
      if url.match?(/\A(https?|mailto):/i)
        url = CGI.unescapeHTML(url)
        label = label&.gsub(EMOJI) { Import::Emoji.for($1) || $& } || url.delete_prefix("mailto:")
        ApplicationController.helpers.tag.a(CGI.unescapeHTML(label), href: url)
      else
        label || url
      end
    end

    # Slack links URLs even inside code, so a link there keeps its address
    def code(text)
      escape_stray_brackets(text.gsub(TOKEN) { $1.split("|").first })
    end

    # Slack escapes < and > itself. One left over means the text wasn't written by Slack.
    def escape_stray_brackets(text)
      text.gsub("<", "&lt;").gsub(">", "&gt;")
    end

    # A fragment can hold another, such as code inside a link's label
    def restore(html, fragments)
      while html.match?(/\u0000\d+\u0000/)
        html = html.gsub(/\u0000(\d+)\u0000/) { fragments[$1.to_i] }
      end

      html
    end
end
