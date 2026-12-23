# Free and Pro workspaces export public channels only. Business+ and Enterprise add private channels and direct messages.
class Import::Slack
  KEPT_SUBTYPES = [ nil, "bot_message", "file_share", "me_message", "thread_broadcast" ]
  CONVERSATION_LISTS = %w[ channels.json groups.json mpims.json dms.json ]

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
        if conversation["is_general"] && (room = unused_first_room)
          room
        else
          Rooms::Open.create!(attributes)
        end
      when "groups.json"
        Rooms::Closed.create_for(attributes, users: members.select(&:active?))
      else
        Rooms::Direct.find_or_create_for(members)
      end
    end

    # Every account starts with an open room. Once that's gone, the oldest room can be a private one, or another channel's.
    def unused_first_room
      room = Room.original

      if room&.open? && room.messages.none? && Import::Origin.where(record: room).none?
        room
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
            html: [ html_of(message), *shares_of(message).map { share_html(it) } ].join,
            reply_to: reply_to(channel, message),
            files: [ message, *shares_of(message) ].flat_map { files_of(it) },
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

    def html_of(message)
      texts = [ message["text"] ] + message.fetch("attachments", []).reject { it["from_url"] }.map { attachment_text(it) }
      texts.compact_blank.map { Import::Slack::Text.new(it, people: people, channels: channel_names).to_html }.join
    end

    # Integrations such as CI and alerting bots post attachments. Link previews have a from_url and are left out.
    def attachment_text(attachment)
      [ attachment["pretext"], attachment["title"], attachment["text"].presence || attachment["fallback"] ].compact_blank.join("\n")
    end

    # Messages someone passed on from another channel. A link to a message has a preview of it too, which isn't a share.
    def shares_of(message)
      message.fetch("attachments", []).select { it["is_share"] }
    end

    # The text of the rare share without a from_url is already read as an attachment
    def share_html(share)
      if share["from_url"] && (text = attachment_text(share)).present?
        author = share.values_at("author_name", "author_subname").compact_blank.first

        "<blockquote>#{Import::Slack::Text.new(text, people: people, channels: channel_names).to_html}</blockquote>" \
          "#{ApplicationController.helpers.tag.cite(author) if author}"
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
