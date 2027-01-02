require "test_helper"

class Import::DiscordTest < ActiveSupport::TestCase
  def self.deflate(content)
    Zlib::Deflate.new(nil, -Zlib::MAX_WBITS).deflate(content, Zlib::FINISH)
  end

  setup do
    stub_dns_resolution "93.184.216.34"
    stub_request(:get, %r{\Ahttps://cdn\.discordapp\.com/avatars/}).to_return(body: file_fixture("moon.jpg").read, headers: { "Content-Type" => "image/jpeg" })
  end

  test "imports channels exported with DiscordChatExporter" do
    import = import_discord("discord_export.zip")

    assert import.completed?
    assert_equal "discord", import.source
    assert_equal [ 2, 2 ], [ import.rooms_total, import.rooms_imported ]

    mira, otto, ci = User.find_by!(name: "Mira Lund"), User.find_by!(name: "Otto"), User.find_by!(name: "CI")
    assert_nil mira.email_address
    assert mira.avatar.attached?
    assert ci.bot?

    general = Rooms::Closed.find_by!(name: "general")
    assert_equal [ users(:david), mira, otto, ci ].sort, general.users.sort

    morning, reply, file, build, thread_reply = general.messages.ordered.to_a
    assert_equal [ mira, otto, otto, ci, otto ], [ morning, reply, file, build, thread_reply ].map(&:creator)
    assert_equal Time.iso8601("2024-03-01T09:01:00Z"), morning.created_at

    assert_equal "<p>Morning <strong>team</strong>, #{ActionText::Attachment.from_attachable(otto).to_html} can you look at snake_case_names? spoiler</p>",
      morning.body.body.to_html
    assert_equal [ [ "👍", otto ], [ ":partyparrot:", mira ] ], morning.boosts.order(:id).map { [ it.content, it.booster ] }

    assert_includes reply.body.body.to_html, %(<cite>Mira Lund <a href="/rooms/#{general.id}/@#{morning.id}">#</a></cite>)
    assert_includes reply.body.body.to_html, "<p>On it &lt;now&gt;</p><pre>puts 1 &lt; 2</pre>"
    assert_equal "Ship it", file.attachment.download

    assert_includes thread_reply.body.body.to_html, "<blockquote><div>Morning team, @Otto can you look at snake_case_names? spoiler</div></blockquote>"
    assert_includes thread_reply.body.body.to_html, "<blockquote>Quoted</blockquote><p>Thread reply</p>"
  end

  test "uploading channels one at a time keeps each person once" do
    import_discord("general.json")

    assert_no_difference -> { User.count } do
      import_discord("thread.json")
    end

    assert_equal 5, Rooms::Closed.find_by!(name: "general").messages.count
  end

  test "a thread whose channel wasn't exported gets a room of its own" do
    import_discord("thread.json")

    assert_equal "Thread reply", Rooms::Closed.find_by!(name: "Morning team").messages.sole.body.body.to_plain_text.lines.last
  end

  test "a private thread keeps a room of its own, for the people in it" do
    import_discord("general.json")
    import_discord("thread.json") { it.sub("GuildPublicThread", "GuildPrivateThread") }

    thread = Rooms::Closed.find_by!(name: "Morning team")
    assert_equal [ users(:david), User.find_by!(name: "Otto") ].sort, thread.users.sort
    assert_equal 4, Rooms::Closed.find_by!(name: "general").messages.count
  end

  test "being mentioned doesn't make someone a member" do
    import_discord("general.json") do |content|
      content.sub(%("mentions": [ { "id": "2", "name": "otto", "nickname": "Otto", "isBot": false } ]),
        %("mentions": [ { "id": "2", "name": "otto", "nickname": "Otto", "isBot": false }, { "id": "9", "name": "zed", "nickname": "Zed", "isBot": false } ]))
    end

    assert User.exists?(name: "Zed")
    assert_not_includes Rooms::Closed.find_by!(name: "general").users, User.find_by!(name: "Zed")
  end

  test "stickers come over as pictures, or by name when they're animations" do
    stub_request(:get, "https://cdn.discordapp.com/stickers/5.png").to_return(body: file_fixture("moon.jpg").read, headers: { "Content-Type" => "image/png" })

    import_discord("general.json") do |content|
      content.sub(%("content": "Build passed"), %("content": "", "stickers": [
        { "id": "5", "name": "Wave", "format": "PngAnimated", "sourceUrl": "https://cdn.discordapp.com/stickers/5.png" },
        { "id": "6", "name": "Dance", "format": "Lottie", "sourceUrl": "https://cdn.discordapp.com/stickers/6.json" } ]))
    end

    wave, dance = Rooms::Closed.find_by!(name: "general").messages.ordered.last(2)
    assert_equal "Wave.png", wave.attachment.filename.to_s
    assert_equal "Dance couldn't be copied over", dance.plain_text_body
  end

  test "messages with only embeds keep them, and files and avatars bundled from Windows are found" do
    zip = Zip::OutputStream.write_buffer do |stream|
      stream.put_next_entry "general.json"
      stream.write fixture_content("general.json")
        .sub(%("content": "Build passed"), %("content": "", "embeds": [ { "title": "Build 42", "timestamp": "2024-03-01T09:00:00+00:00", "author": { "name": "CI" }, "description": "All green", "fields": [ { "name": "Branch", "value": "main" } ] } ]))
        .sub(%("url": "general.json_Files/notes-1A2B.txt")) { %("url": "general.json_Files\\\\notes-1A2B.txt") }
        .gsub(%("avatarUrl": "https://cdn.discordapp.com/avatars/1/a.png")) { %("avatarUrl": "general.json_Files\\\\avatar-1.jpg") }
      stream.put_next_entry "general.json_Files/notes-1A2B.txt"
      stream.write "Ship it"
      stream.put_next_entry "general.json_Files/avatar-1.jpg"
      stream.write file_fixture("moon.jpg").binread
    end

    perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(zip.string), filename: "discord.zip" })
    end

    general = Rooms::Closed.find_by!(name: "general")
    assert_equal "Ship it", general.messages.ordered.third.attachment.download
    assert_equal "<p>Build 42<br>All green<br><strong>Branch</strong><br>main</p>", general.messages.ordered.fourth.body.body.to_html
    assert User.find_by!(name: "Mira Lund").avatar.attached?
  end

  test "files bundled beside a channel with accents in its name are found" do
    zip = Zip::OutputStream.write_buffer do |stream|
      stream.put_next_entry "général.json"
      stream.write fixture_content("general.json").sub("general.json_Files/", "général.json_Files/".unicode_normalize(:nfd).b)
      stream.put_next_entry "général.json_Files/notes-1A2B.txt"
      stream.write "Ship it"
    end

    perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(zip.string), filename: "discord.zip" })
    end

    assert_equal "Ship it", Rooms::Closed.find_by!(name: "general").messages.ordered.third.attachment.download
  end

  test "files bundled under a name with a percent sign are found" do
    zip = Zip::OutputStream.write_buffer do |stream|
      stream.put_next_entry "100%Dance.json"
      stream.write fixture_content("general.json").sub("general.json_Files/", "100%Dance.json_Files/")
      stream.put_next_entry "100%Dance.json_Files/notes-1A2B.txt"
      stream.write "Ship it"
    end

    perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(zip.string), filename: "discord.zip" })
    end

    assert_equal "Ship it", Rooms::Closed.find_by!(name: "general").messages.ordered.third.attachment.download
  end

  { "can't be read" => "\xFF".b * 12, "is larger than the zip says" => deflate("Ship it" * 11) }.each do |damage, content|
    test "a bundled file that #{damage} doesn't stop the import" do
      zip = Zip::OutputStream.write_buffer do |stream|
        stream.put_next_entry "general.json"
        stream.write fixture_content("general.json")
        stream.put_next_entry "general.json_Files/notes-1A2B.txt"
        stream.write "Ship it" * 10
      end

      import = perform_enqueued_jobs only: ImportJob do
        Import.create!(creator: users(:david), export: { io: StringIO.new(zip.string.sub(self.class.deflate("Ship it" * 10)) { content }), filename: "discord.zip" })
      end

      assert import.reload.completed?
      assert_equal "notes.txt couldn't be copied over", Rooms::Closed.find_by!(name: "general").messages.ordered.third.plain_text_body
    end
  end

  test "a damaged JSON among the bundled files doesn't stop the import" do
    zip = Zip::OutputStream.write_buffer do |stream|
      stream.put_next_entry "general.json"
      stream.write fixture_content("general.json").sub("notes-1A2B.txt", "notes-1A2B.json")
      stream.put_next_entry "general.json_Files/notes-1A2B.json"
      stream.write "Ship it" * 10
    end

    import = perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(zip.string.sub(self.class.deflate("Ship it" * 10)) { "\xFF".b * 12 }), filename: "discord.zip" })
    end

    assert import.reload.completed?
    assert_equal "notes.txt couldn't be copied over", Rooms::Closed.find_by!(name: "general").messages.ordered.third.plain_text_body
  end

  test "slash command replies are kept, link previews on people's messages aren't" do
    import_discord("general.json") do |content|
      content
        .sub(%("id": "303", "type": "Default"), %("id": "303", "type": "20"))
        .sub(%("content": "On it <now>), %("embeds": [ { "title": "A preview" } ], "content": "On it <now>))
    end

    general = Rooms::Closed.find_by!(name: "general")
    assert general.messages.exists?(creator: User.find_by!(name: "CI"))
    assert_not general.messages.any? { it.body.body.to_html.include?("A preview") }
  end

  test "forwarded messages are quoted once, with their embeds and files" do
    embed = { title: "Checkout", description: "2 tests **failed**" }

    import_forwards(
      { content: "Morning **team**" },
      { content: "", embeds: [ embed ] },
      { content: "Build failed", embeds: [ embed ] },
      { content: "See https://example.com/plan", embeds: [ { title: "A preview" } ] },
      { content: "", attachments: [ { url: "general.json_Files/notes-1A2B.txt", fileName: "plan.txt" } ] })

    *quotes, file = Rooms::Closed.find_by!(name: "general").messages.where(creator: User.find_by!(name: "CI")).ordered.last(5)
    assert_equal [ "<p>Morning <strong>team</strong></p>", "<p>Checkout<br>2 tests <strong>failed</strong></p>",
      "<p>Build failed</p><p>Checkout<br>2 tests <strong>failed</strong></p>", "<p>See https://example.com/plan</p>" ],
      quotes.map { it.body.body.to_html[%r{\A<blockquote>(.*)</blockquote>\z}, 1] }
    assert_equal [ "plan.txt", "Ship it" ], [ file.attachment.filename.to_s, file.attachment.download ]
  end

  test "a bundled file over the attachment limit isn't read" do
    with_max_attachment_size 3.bytes do
      import_discord("discord_export.zip")
    end

    assert_equal "notes.txt couldn't be copied over", Rooms::Closed.find_by!(name: "general").messages.ordered.third.plain_text_body
  end

  test "messages exported newest first are imported oldest first" do
    import_discord("general.json") do |content|
      JSON.parse(content).then { it.merge("messages" => it["messages"].reverse) }.to_json
    end

    general = Rooms::Closed.find_by!(name: "general")
    assert_equal general.messages.order(:created_at).ids, general.messages.order(:id).ids
  end

  test "a channel named messages is still a channel" do
    import_discord("general.json") { it.sub(%("name": "general"), %("name": "messages")) }

    assert_equal 4, Rooms::Closed.find_by!(name: "messages").messages.count
  end

  test "an upload that isn't an export fails with a reason" do
    import = perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(%({ "hello": "world" })), filename: "export.json" })
    end

    assert import.reload.failed?
    assert_equal "unreadable", import.failure
  end

  private
    def import_discord(name, &edit)
      content = fixture_content(name)
      content = edit.call(content) if edit

      perform_enqueued_jobs only: ImportJob do
        Import.create!(creator: users(:david), export: { io: StringIO.new(content), filename: name })
      end

      Import.last
    end

    def import_forwards(*forwards)
      import_discord("discord_export.zip") do |content|
        zip = Zip::File.open_buffer(content)
        export = JSON.parse(zip.read("general.json"))

        export["messages"] += forwards.map.with_index do |forward, index|
          { id: "60#{index}", type: "Default", timestamp: "2024-03-01T09:1#{index}:00+00:00", content: "", author: export["messages"].last["author"],
            reference: { type: "Forward", messageId: "301" }, forwardedMessage: { attachments: [], embeds: [], stickers: [], **forward } }
        end

        zip.get_output_stream("general.json") { it.write export.to_json }
        zip.write_buffer.string
      end
    end

    def fixture_content(name)
      if name.end_with?(".zip")
        file_fixture(name).binread
      else
        Zip::File.open(file_fixture("discord_export.zip")) { it.read(name) }
      end
    end
end
