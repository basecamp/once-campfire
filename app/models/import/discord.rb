# Reads channels exported with DiscordChatExporter: a JSON file per channel, uploaded on its own or zipped together.
# Discord has no export of a whole server. Threads are exported as channels of their own.
#
# An export doesn't say who could see a channel, so each one becomes a closed room for the people who took part in it
# and whoever imported it. Public threads fold back into the room of the channel they started in.
class Import::Discord
  KEPT_TYPES = %w[ Default Reply ]
  THREAD_TYPES = %w[ GuildPublicThread GuildPrivateThread GuildNewsThread ]
  PUBLIC_THREAD_TYPES = %w[ GuildPublicThread GuildNewsThread ]

  def initialize(archive, import:)
    @archive, @import = archive, import
  end

  def readable?
    channels.any? || threads.any?
  end

  def import
    @import.rooms_found(channels.size + threads.size)

    (channels + threads).each do |path, channel|
      room = room_for(channel)
      participants = import_messages(room, path, channel)
      room.memberships.grant_to(participants.uniq - room.users.to_a)
      @import.room_imported room
    end
  end

  private
    def channels
      exports.reject { |_, channel| channel["type"].in?(THREAD_TYPES) }
    end

    def threads
      exports.select { |_, channel| channel["type"].in?(THREAD_TYPES) }
    end

    # Reads only the start of each file, where DiscordChatExporter writes the guild and channel before the messages
    def exports
      @exports ||= @archive.json_paths.filter_map do |path|
        if channel = Import::Discord::Header.new(@archive.head(path)).channel
          [ path, channel ]
        end
      end
    end

    def people
      @people ||= Import::Discord::People.new
    end

    def room_for(channel)
      Import::Origin.find_or_create("discord/room/#{channel["id"]}") do
        parent_room_of(channel) || Rooms::Closed.create_for({ name: channel["name"].presence || "Discord", creator: @import.creator }, users: [ @import.creator ])
      end
    end

    # A private thread keeps a room of its own, as does a thread whose channel wasn't exported
    def parent_room_of(channel)
      if channel["type"].in?(PUBLIC_THREAD_TYPES)
        Import::Origin.record_for("discord/room/#{channel["categoryId"]}")
      end
    end

    def import_messages(room, path, channel)
      writer = Import::Writer.new(room, import: @import)
      thread_starter = thread_starter_of(channel)

      messages_in(path).flat_map do |message|
        writer.write(
          key: "discord/message/#{message["id"]}",
          creator: people.author_of(message),
          created_at: Time.iso8601(message["timestamp"]),
          html: Import::Discord::Text.new(message["content"], mentions: mentions_of(message)).to_html,
          reply_to: reply_to(message) || thread_starter,
          files: files_of(message, path),
          reactions: reactions_of(message))

        [ people.author_of(message), *mentions_of(message).values ]
      end
    end

    # A thread's id is the id of the message it started from
    def thread_starter_of(channel)
      if channel["type"].in?(THREAD_TYPES)
        "discord/message/#{channel["id"]}"
      end
    end

    def messages_in(path)
      @archive.json(path)["messages"].select { it["type"].in?(KEPT_TYPES) }.sort_by { Time.iso8601(it["timestamp"]) }
    end

    def reply_to(message)
      if id = message.dig("reference", "messageId")
        "discord/message/#{id}"
      end
    end

    def mentions_of(message)
      message.fetch("mentions", []).to_h { [ people.display_name(it), people[it] ] }
    end

    def files_of(message, path)
      message.fetch("attachments", []).map do |attachment|
        name, url = attachment["fileName"], attachment["url"]

        if url.match?(/\Ahttps?:/i)
          Import::Writer::Upload.new(name: name, fetch: -> { Import::Download.new(url, name: name).file })
        else
          Import::Writer::Upload.new(name: name, fetch: -> { local_file(path, url) })
        end
      end
    end

    # Exporting with --media saves attachments beside the JSON and links to them by relative path
    def local_file(path, url)
      local_path = File.join(File.dirname(path), URI::RFC2396_PARSER.unescape(url)).delete_prefix("./")

      if @archive.exist?(local_path)
        StringIO.new(@archive.read(local_path))
      end
    end

    def reactions_of(message)
      message.fetch("reactions", []).to_h do |reaction|
        [ emoji_for(reaction["emoji"]), reaction.fetch("users", []).map { people[it] } ]
      end.select { |content, _| content.size <= 16 }
    end

    def emoji_for(emoji)
      if emoji["id"].present?
        ":#{emoji["name"]}:"
      else
        emoji["name"]
      end
    end
end
