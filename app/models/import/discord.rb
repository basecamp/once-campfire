# Reads channels exported with DiscordChatExporter: a JSON file per channel, uploaded on its own or zipped together.
# Discord has no export of a whole server. Threads are exported as channels of their own, and are folded back into
# the channel they started in.
class Import::Discord
  KEPT_TYPES = %w[ Default Reply ]
  THREAD_TYPES = %w[ GuildPublicThread GuildPrivateThread GuildNewsThread ]
  DIRECT_TYPES = %w[ DirectTextChat DirectGroupTextChat ]

  def initialize(archive, import:)
    @archive, @import = archive, import
    @written = {}
  end

  def readable?
    exports.any?
  end

  def import
    @import.rooms_found(channels.size)

    channels.each do |path, export|
      import_messages room_for(export), path, export
      @import.room_imported
    end

    threads.each do |path, export|
      if room = rooms[export.dig("channel", "categoryId")]
        import_messages room, path, export, thread_starter: @written[export.dig("channel", "id")]
      end
    end
  end

  private
    def exports
      @exports ||= @archive.json_paths.filter_map do |path|
        export = @archive.json(path)
        [ path, export ] if export.is_a?(Hash) && export.key?("channel") && export.key?("messages")
      end
    end

    def channels
      exports.reject { |_, export| thread?(export) }
    end

    def threads
      exports.select { |_, export| thread?(export) }
    end

    def thread?(export)
      export.dig("channel", "type").in?(THREAD_TYPES)
    end

    def rooms
      @rooms ||= {}
    end

    def people
      @people ||= Import::Discord::People.new(@archive)
    end

    def room_for(export)
      channel = export["channel"]

      rooms[channel["id"]] ||= if channel["type"].in?(DIRECT_TYPES)
        Rooms::Direct.find_or_create_for(export["messages"].map { people.author_of(it) }.uniq)
      else
        Rooms::Open.create!(name: channel["name"], creator: @import.creator)
      end
    end

    def import_messages(room, path, export, thread_starter: nil)
      writer = Import::Writer.new(room)

      export["messages"].select { it["type"].in?(KEPT_TYPES) }.sort_by { it["timestamp"] }.each do |message|
        @written[message["id"]] = writer.write(
          creator: people.author_of(message),
          created_at: Time.iso8601(message["timestamp"]),
          html: Import::Discord::Text.new(message["content"], mentions: mentions_of(message)).to_html,
          reply_to: @written[message.dig("reference", "messageId")] || thread_starter,
          files: files_of(message, path),
          reactions: reactions_of(message))
      end
    end

    def mentions_of(message)
      Array(message["mentions"]).to_h { [ people.display_name(it), people[it] ] }
    end

    def files_of(message, path)
      Array(message["attachments"]).map do |attachment|
        url = attachment["url"]

        if url.match?(/\Ahttps?:/i)
          Import::Writer::Upload.new(name: attachment["fileName"], io: Import::Download.new(url).file, url: url)
        else
          Import::Writer::Upload.new(name: attachment["fileName"], io: local_file(path, url), url: nil)
        end
      end
    end

    # Exporting with --media saves attachments beside the JSON and links to them by relative path.
    def local_file(path, url)
      if content = @archive.read(File.join(File.dirname(path), CGI.unescape(url)).delete_prefix("./"))
        StringIO.new(content)
      end
    end

    def reactions_of(message)
      Array(message["reactions"]).to_h do |reaction|
        emoji = reaction["emoji"]
        [ emoji["id"].present? ? ":#{emoji["name"]}:" : emoji["name"], Array(reaction["users"]).map { people[it] } ]
      end.select { |content, _| content.size <= 16 }
    end
end
