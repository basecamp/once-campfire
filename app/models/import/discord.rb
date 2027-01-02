# Reads channels exported with DiscordChatExporter: a JSON file per channel, uploaded on its own or zipped together.
# Discord has no export of a whole server. Threads are exported as channels of their own.
#
# An export doesn't say who could see a channel, so each one becomes a closed room for the people who wrote in it
# and whoever imported it. Public threads fold back into the room of the channel they started in.
class Import::Discord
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
      authors = import_messages(room, path, channel)
      room.memberships.grant_to(authors.uniq - room.users.to_a)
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
      @people ||= Import::Discord::People.new(import: @import, file_for: method(:file_for))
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

      Import::Discord::Messages.new(@archive, path).map do |message|
        author = people.author_of(message, path: path)

        writer.write(
          key: "discord/message/#{message["id"]}",
          creator: author,
          created_at: Time.iso8601(message["timestamp"]),
          html: [ html_of(message, path), forwarded_html(message, path) ].join,
          reply_to: reply_to(message) || thread_starter,
          files: [ message, message["forwardedMessage"] ].compact.flat_map { files_of(it, path) },
          reactions: reactions_of(message, path))

        author
      end
    end

    # A thread's id is the id of the message it started from
    def thread_starter_of(channel)
      if channel["type"].in?(THREAD_TYPES)
        "discord/message/#{channel["id"]}"
      end
    end

    def reply_to(message)
      if !message["forwardedMessage"] && (id = message.dig("reference", "messageId"))
        "discord/message/#{id}"
      end
    end

    def html_of(message, path)
      [ message["content"], *embeds_of(message).map { embed_text(it) } ].compact_blank.map do |text|
        Import::Discord::Text.new(text, mentions: mentions_of(message, path)).to_html
      end.join
    end

    # DiscordChatExporter doesn't say who wrote it, and refers to the original as if this answered it
    def forwarded_html(message, path)
      if message["forwardedMessage"] && (html = html_of(message["forwardedMessage"], path)).present?
        "<blockquote>#{html}</blockquote>"
      end
    end

    # Bots and webhooks post embeds. On anyone else's message, an embed is the preview of a link it contains. A forwarded
    # message doesn't say who wrote it, but without a link there's nothing to preview.
    def embeds_of(message)
      if message["content"].blank? || message.dig("author", "isBot") || (message["author"].nil? && !message["content"].match?(%r{https?://}))
        message.fetch("embeds", [])
      else
        []
      end
    end

    def embed_text(embed)
      fields = embed.fetch("fields", []).map { "**#{it["name"]}**\n#{it["value"]}" }
      [ embed["title"], embed["description"], *fields ].compact_blank.join("\n")
    end

    def mentions_of(message, path)
      message.fetch("mentions", []).to_h { [ people.display_name(it), people[it, path: path] ] }
    end

    def files_of(message, path)
      attachments = message.fetch("attachments", []).map do |attachment|
        Import::Writer::Upload.new(name: attachment["fileName"], fetch: -> { file_for(path, attachment["url"], name: attachment["fileName"]) })
      end

      attachments + stickers_of(message, path) + pictures_of(message, path)
    end

    def pictures_of(message, path)
      pictures = embeds_of(message).flat_map { [ it["image"], *it["images"] ] }

      pictures.compact.filter_map { it["url"].presence }.uniq.map do |url|
        name = File.basename(url[/\A[^?]*/].tr("\\", "/"))

        Import::Writer::Upload.new(name: name, fetch: -> { file_for(path, url, name: name, timeouts: picture_timeouts) }, url: url[/\Ahttps?:.*/i])
      end
    end

    def picture_timeouts
      @picture_timeouts ||= Hash.new(0)
    end

    # Some are animations in JSON, which can't be shown
    def stickers_of(message, path)
      message.fetch("stickers", []).map do |sticker|
        extension = File.extname(sticker["sourceUrl"]).then { it unless it == ".json" }
        name = "#{sticker["name"]}#{extension}"

        Import::Writer::Upload.new(name: name, fetch: -> { file_for(path, sticker["sourceUrl"], name: name) if extension })
      end
    end

    # Exporting with "Download assets" saves files beside the JSON and links to them by a relative path, written with
    # backslashes on Windows
    def file_for(path, url, name:, **options)
      if url.match?(/\Ahttps?:/i)
        Import::Download.new(url, name: name, **options).file
      else
        local_path = File.join(File.dirname(path), URI::RFC2396_PARSER.unescape(url).tr("\\", "/")).delete_prefix("./").unicode_normalize

        if @archive.exist?(local_path) && Message.attachment_size_allowed?(@archive.size(local_path))
          StringIO.new(@archive.read(local_path))
        end
      end
    end

    def reactions_of(message, path)
      message.fetch("reactions", []).to_h do |reaction|
        [ emoji_for(reaction["emoji"]), reaction.fetch("users", []).map { people[it, path: path] } ]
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
