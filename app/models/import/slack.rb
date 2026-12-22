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

    def html_of(message)
      texts = [ message["text"] ] + message.fetch("attachments", []).reject { it["from_url"] }.map { attachment_text(it) }
      texts.compact_blank.map { Import::Slack::Text.new(it, people: people, channels: channel_names).to_html }.join
    end

    # Integrations such as CI and alerting bots post attachments. Link previews have a from_url and are left out.
    def attachment_text(attachment)
      [ attachment["pretext"], attachment["title"], attachment["text"].presence || attachment["fallback"] ].compact_blank.join("\n")
    end

    def reply_to(channel, message)
      if message["thread_ts"] && message["thread_ts"] != message["ts"]
        "slack/message/#{channel}/#{message["thread_ts"]}"
      end
    end

    def files_of(message)
      kept_outside, uploaded = message.fetch("files", []).partition { it["mode"] == "external" }

      uploads_of(uploaded) + links_to(kept_outside, message)
    end

    # Files on Google Drive and the like, which Slack only has the address of. The text can link to them already.
    def links_to(files, message)
      linked = message["text"].to_s.scan(Import::Slack::Text::TOKEN).map { |(link)| target_of(link.split("|").first) }

      files.reject { it["url_private"].present? && target_of(it["url_private"]).in?(linked) }.map do |file|
        Import::Writer::Upload.new(name: file["title"] || file["name"] || "A file", url: file["url_private"].to_s[/\Ahttps?:.*/i])
      end
    end

    # The same file can be linked to with other options for sharing or showing it. Any other parameter can be its id.
    def target_of(url)
      address, query = CGI.unescapeHTML(url.to_s).sub(/#.*/, "").split("?", 2)
      [ address, query.to_s.split("&").reject { it.split("=").first.in?(%w[ usp gid ]) } ]
    end

    def uploads_of(files)
      files.reject { it["mode"].in?(%w[ tombstone hidden_by_limit ]) }.map do |file|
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
