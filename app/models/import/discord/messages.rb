# The messages of a channel, oldest first. Each one goes to a file on disk as soon as it's read, and only its time and
# its place in that file stay in memory.
class Import::Discord::Messages
  include Enumerable

  # DiscordChatExporter names the kinds it knows, and writes the rest, such as slash command replies, as numbers
  SYSTEM_TYPES = %w[ RecipientAdd RecipientRemove Call ChannelNameChange ChannelIconChange ChannelPinnedMessage GuildMemberJoin ThreadCreated ]

  def initialize(archive, path)
    @archive, @path = archive, path
  end

  def each
    # An anonymous file has no name to be found by, so it's gone even if the process is killed
    Tempfile.create(anonymous: true) do |file|
      file.binmode

      places_in(file).each do |_, offset, size|
        yield JSON.parse(file.pread(size, offset))
      end
    end
  end

  private
    def places_in(file)
      @archive.json(@path) { message?(it) ? put_away(it, file) : it }["messages"].compact.sort_by(&:first)
    end

    def message?(value)
      value.is_a?(Hash) && %w[ id timestamp author ].all? { value.key?(it) }
    end

    def put_away(message, file)
      unless message["type"].in?(SYSTEM_TYPES)
        offset = file.pos
        [ Time.iso8601(message["timestamp"]), offset, file.write(JSON.generate(message)) ]
      end
    end
end
