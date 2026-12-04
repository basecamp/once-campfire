# DiscordChatExporter writes the guild and the channel ahead of the messages, so reading the start of a file tells
# whether it's a channel export, without parsing a file that can run to hundreds of megabytes.
class Import::Discord::Header
  # The messages property, not a channel or guild called "messages": inside a string its quotes would be escaped
  MESSAGES = /(?<!\\)"messages"\s*:\s*\[/

  def initialize(head)
    @head = head
  end

  def channel
    if index = @head.index(MESSAGES)
      JSON.parse(@head[0...index].sub(/,\s*\z/, "") + "}")["channel"]
    end
  rescue JSON::ParserError
    nil
  end
end
