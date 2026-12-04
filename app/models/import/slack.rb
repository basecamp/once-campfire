# Reads a Slack workspace export: users.json, a list per kind of conversation, and a folder of daily message files for each.
# Free and Pro workspaces export public channels only. Business+ and Enterprise add private channels and direct messages.
class Import::Slack
  KEPT_SUBTYPES = [ nil, "bot_message", "file_share", "me_message", "thread_broadcast" ]

  def initialize(archive, import:)
    @archive, @import = archive, import
  end

  def readable?
    @archive.exist?("users.json") && @archive.exist?("channels.json")
  end

  def import
    conversations = rooms_for("channels.json") + rooms_for("groups.json") + rooms_for("mpims.json") + rooms_for("dms.json")
    @import.rooms_found(conversations.size)

    conversations.each do |room, folder|
      import_messages room, folder
      @import.room_imported
    end
  end

  private
    def people
      @people ||= Import::Slack::People.new(@archive.json("users.json"), fallback: @import.creator)
    end

    def rooms_for(list)
      Array(@archive.json(list)).map do |conversation|
        [ room_for(list, conversation), conversation["name"] || conversation["id"] ]
      end
    end

    def room_for(list, conversation)
      members = Array(conversation["members"]).filter_map { people[it] }
      attributes = { name: conversation["name"], creator: people[conversation["creator"]] || @import.creator }

      case list
      when "channels.json"
        conversation["is_general"] && untouched_original_room || Rooms::Open.create!(attributes)
      when "groups.json"
        Rooms::Closed.create_for(attributes, users: members.select(&:active?))
      else
        Rooms::Direct.find_or_create_for(members)
      end
    end

    # A fresh account's first room takes the place of Slack's #general, rather than sitting empty beside it.
    def untouched_original_room
      Room.original.then { it if it.messages.none? }
    end

    def import_messages(room, folder)
      writer = Import::Writer.new(room)
      written = {}

      messages_in(folder).each do |message|
        written[message["ts"]] = writer.write(
          creator: people.author_of(message),
          created_at: Time.at(message["ts"].to_r),
          html: Import::Slack::Text.new(message["text"], people: people).to_html,
          reply_to: (written[message["thread_ts"]] unless message["thread_ts"] == message["ts"]),
          files: files_of(message),
          reactions: reactions_of(message))
      end
    end

    def messages_in(folder)
      @archive.json_paths.grep(%r{\A#{Regexp.escape(folder)}/\d{4}-\d{2}-\d{2}\.json\z})
        .flat_map { @archive.json(it) }
        .select { it["type"] == "message" && it["subtype"].in?(KEPT_SUBTYPES) }
        .sort_by { it["ts"].to_r }
    end

    def files_of(message)
      Array(message["files"]).reject { it["mode"].in?(%w[ tombstone hidden_by_limit external ]) }.map do |file|
        url = file["url_private_download"] || file["url_private"]
        Import::Writer::Upload.new(name: file["name"] || file["title"], io: url && Import::Download.new(url).file, url: url)
      end
    end

    def reactions_of(message)
      Array(message["reactions"]).to_h do |reaction|
        [ Import::Emoji.for(reaction["name"]) || ":#{reaction["name"]}:", Array(reaction["users"]).filter_map { people[it] } ]
      end.select { |content, _| content.size <= 16 }
    end
end
