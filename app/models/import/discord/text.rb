# Turns Discord's markdown into HTML. DiscordChatExporter writes mentions as @name, and lists who they are.
class Import::Discord::Text
  CODE_BLOCK = /```(?:[\w+-]*\n)?(.*?)```/m
  INLINE_CODE = /`([^`\n]+)`/
  # A label can have brackets in it, and an address parentheses
  LINK = /\[((?:[^\[\]\n]|\[[^\[\]\n]*\])+)\]\((https?:\/\/(?:\([^()\s]*\)|[^)\s])+)\)/
  URL = %r{https?://[^\s<>]+}
  CUSTOM_EMOJI = /<a?:(\w+):\d+>/
  STYLES = { "**" => "strong", "__" => "u", "*" => "em", "_" => "em", "~~" => "s", "||" => nil }
  QUOTE_REST = ">>> "

  def initialize(content, mentions: {})
    @content = content.to_s
    @mentions = mentions.sort_by { |name, _| -name.length }
  end

  def to_html
    @content.split(CODE_BLOCK).each_with_index.map do |part, index|
      if index.odd?
        "<pre>#{ERB::Util.h(part.chomp)}</pre>"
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
          [ true, line.delete_prefix(QUOTE_REST) ]
        elsif quoting_rest
          [ true, line ]
        elsif line.start_with?("> ") || line == ">"
          [ true, line.delete_prefix(">").strip ]
        else
          [ false, line ]
        end
      end
    end

    def inline(line)
      fragments = []
      protect = ->(html) { fragments << html; "\u0000#{fragments.size - 1}\u0000" }

      line = line.gsub(INLINE_CODE) { protect.(helpers.tag.code($1)) }
      line = line.gsub(LINK) { protect.(helpers.tag.a(styled($1).html_safe, href: $2)) }
      line = line.gsub(URL) { protect.(ERB::Util.h($&)) }
      line = @mentions.reduce(line) do |mentioned, (name, user)|
        mentioned.gsub(/@#{Regexp.escape(name)}(?![[:alnum:]])/) { protect.(ActionText::Attachment.from_attachable(user).to_html) }
      end

      restore(styled(line), fragments)
    end

    def styled(text)
      text = ERB::Util.h(text.gsub(CUSTOM_EMOJI) { ":#{$1}:" })
      STYLES.reduce(text) { |html, (marker, tag)| style(html, marker, tag) }
    end

    # || marks a spoiler, which Campfire shows as plain text
    def style(text, marker, tag)
      m = Regexp.escape(marker)

      text.gsub(/(?<![[:alnum:]])#{m}(?=\S)(.*?\S)#{m}(?![[:alnum:]])/) do
        if tag
          "<#{tag}>#{$1}</#{tag}>"
        else
          $1
        end
      end
    end

    def helpers
      ApplicationController.helpers
    end

    # A fragment can hold another, such as code inside a link's label
    def restore(html, fragments)
      while html.match?(/\u0000\d+\u0000/)
        html = html.gsub(/\u0000(\d+)\u0000/) { fragments[$1.to_i] }
      end

      html
    end
end
