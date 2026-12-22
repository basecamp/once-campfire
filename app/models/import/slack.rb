# Free and Pro workspaces export public channels only. Business+ and Enterprise add private channels and direct messages.
class Import::Slack
  KEPT_SUBTYPES = [ nil, "bot_message", "file_share", "me_message", "thread_broadcast" ]
  CONVERSATION_LISTS = %w[ channels.json groups.json mpims.json dms.json ]
  APP_BLOCKS = %w[ section header context image divider actions ]

  def initialize(archive, import:)
    @archive, @import = archive, import
  end

  def readable?
    @archive.exist?("users.json") && @archive.exist?("channels.json")
  end

  def import
    conversations = CONVERSATION_LISTS.select { @archive.exist?(it) }.flat_map { |list| @archive.json(list).map { [ list, it ] } }
    @import.rooms_found(conversations.size)

    conversations.each do |list, conversation|
      room = room_for(list, conversation)
      import_messages room, conversation
      @import.room_imported room
    end
  end

  private
    def people
      @people ||= Import::Slack::People.new(@archive.json("users.json"), import: @import)
    end

    def channel_names
      @channel_names ||= @archive.json("channels.json").to_h { [ it["id"], it["name"] ] }
    end

    # People are found or created first: that can download avatars, which mustn't hold the transaction open
    def room_for(list, conversation)
      creator = people.member(conversation["creator"]) || @import.creator
      members = conversation.fetch("members", []).map { people[it] }

      Import::Origin.find_or_create("slack/room/#{conversation["id"]}") do
        create_room(list, conversation, creator, members)
      end
    end

    def create_room(list, conversation, creator, members)
      attributes = { name: conversation["name"], creator: creator }

      case list
      when "channels.json"
        if conversation["is_general"] && Room.original.messages.none?
          Room.original
        else
          Rooms::Open.create!(attributes)
        end
      when "groups.json"
        Rooms::Closed.create_for(attributes, users: members.select(&:active?))
      else
        Rooms::Direct.find_or_create_for(members)
      end
    end

    def import_messages(room, conversation)
      writer = Import::Writer.new(room, import: @import)
      channel = conversation["id"]

      days_in(conversation["name"] || channel).each do |path|
        messages_in(path).each do |message|
          writer.write(
            key: "slack/message/#{channel}/#{message["ts"]}",
            creator: people.author_of(message),
            created_at: Time.at(message["ts"].to_r),
            html: html_of(message),
            reply_to: reply_to(channel, message),
            files: files_of(message),
            reactions: reactions_of(message))
        end
      end
    end

    def days_in(folder)
      days_by_folder.fetch(folder, [])
    end

    def days_by_folder
      @days_by_folder ||= @archive.json_paths.grep(%r{\A[^/]+/\d{4}-\d{2}-\d{2}\.json\z}).group_by { File.dirname(it) }
    end

    def messages_in(path)
      @archive.json(path)
        .select { it["type"] == "message" && it["subtype"].in?(KEPT_SUBTYPES) }
        .sort_by { it["ts"].to_r }
    end

    # Apps lay their messages out in blocks, and add a text for notifications. What people write is a rich_text block, and
    # the text says the same, so the text is kept for that and any other block not read here.
    def blocks_text(message)
      blocks = Array(message["blocks"])

      if blocks.all? { it["type"].in?(APP_BLOCKS) }
        blocks.reject { it["type"] == "actions" }
          .flat_map { [ it["title"], it["text"], *it["fields"], *it["elements"] ] }
          .compact.map { block_text(it) }.compact_blank.join("\n")
      end
    end

    def block_text(object)
      if object["type"] == "plain_text"
        Import::Slack::Text.literal(object["text"])
      else
        object["text"]
      end
    end

    def html_of(message)
      attachments = message.fetch("attachments", []).reject { it["from_url"] || it["is_app_unfurl"] }
      texts = [ blocks_text(message).presence || message["text"], *attachments.flat_map { [ attachment_text(it), it["footer"] ] } ]
      texts.compact_blank.map { Import::Slack::Text.new(it, people: people, channels: channel_names).to_html }.join
    end

    # Integrations such as CI and alerting bots post attachments. Link previews are left out: they have a from_url, or
    # is_app_unfurl when an app makes them.
    def attachment_text(attachment)
      fields = Array(attachment["fields"]).flat_map { [ field_title(it), it["value"] ] }
      details = [ attachment["text"], *fields, blocks_text(attachment) ].compact_blank.presence || [ attachment["fallback"] ]

      [ attachment["pretext"], attachment["title"], *details ].compact_blank.join("\n")
    end

    def field_title(field)
      if field["title"].present?
        "*#{Import::Slack::Text.literal(field["title"].strip)}*"
      end
    end

    def reply_to(channel, message)
      if message["thread_ts"] && message["thread_ts"] != message["ts"]
        "slack/message/#{channel}/#{message["thread_ts"]}"
      end
    end

    def files_of(message)
      message.fetch("files", []).reject { it["mode"].in?(%w[ tombstone hidden_by_limit external ]) }.map do |file|
        name = file["name"] || file["title"] || "A file"
        url = file["url_private_download"] || file["url_private"]

        Import::Writer::Upload.new(name: name, fetch: -> { Import::Download.new(url, name: name).file })
      end
    end

    def reactions_of(message)
      message.fetch("reactions", []).to_h do |reaction|
        [ Import::Emoji.for(reaction["name"]) || ":#{reaction["name"]}:", reaction.fetch("users", []).map { people[it] } ]
      end.select { |content, _| content.size <= 16 }
    end
end
