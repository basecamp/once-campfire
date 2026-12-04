# Turns Discord's markdown into HTML. DiscordChatExporter writes mentions as @name, and lists who they are.
class Import::Discord::Text
  CODE_BLOCK = /```(?:[\w+-]*\n)?(.*?)```/m
  INLINE_CODE = /`([^`\n]+)`/
  STYLES = { "**" => "strong", "__" => "u", "*" => "em", "_" => "em", "~~" => "s", "||" => "span" }

  def initialize(content, mentions: {})
    @content = content.to_s
    @mentions = mentions
  end

  def to_html
    @content.split(CODE_BLOCK).map.with_index do |part, index|
      index.odd? ? "<pre>#{ERB::Util.h(part.chomp)}</pre>" : paragraphs(part)
    end.join
  end

  private
    def paragraphs(text)
      lines = text.strip.lines(chomp: true)
      quoted_from = lines.index { it.start_with?(">>> ") }
      lines = lines.map.with_index { |line, index| quoted_from && index >= quoted_from ? "> #{line.delete_prefix(">>> ")}" : line }

      lines.slice_when { |a, b| quote?(a) != quote?(b) }.map do |group|
        if quote?(group.first)
          "<blockquote>#{group.map { inline(it.delete_prefix(">").strip) }.join("<br>")}</blockquote>"
        else
          "<p>#{group.map { inline(it) }.join("<br>")}</p>"
        end
      end.join
    end

    def quote?(line)
      line.start_with?("> ") || line == ">"
    end

    def inline(line)
      fragments = []
      protect = ->(html) { fragments << html; "\u0000#{fragments.size - 1}\u0000" }

      line = line.gsub(INLINE_CODE) { protect.("<code>#{ERB::Util.h($1)}</code>") }
      line = @mentions.reduce(line) do |mentioned, (name, user)|
        mentioned.gsub("@#{name}") { protect.(ActionText::Attachment.from_attachable(user).to_html) }
      end
      line = ERB::Util.h(line)
      line = STYLES.reduce(line) do |styled, (marker, tag)|
        m = Regexp.escape(marker)
        styled.gsub(/(?<![[:alnum:]])#{m}(?=\S)(.*?\S)#{m}(?![[:alnum:]])/) { tag == "span" ? $1 : "<#{tag}>#{$1}</#{tag}>" }
      end

      line.gsub(/\u0000(\d+)\u0000/) { fragments[$1.to_i] }
    end
end
