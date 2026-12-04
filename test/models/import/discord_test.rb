require "test_helper"

class Import::DiscordTest < ActiveSupport::TestCase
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

    def fixture_content(name)
      if name.end_with?(".zip")
        file_fixture(name).binread
      else
        Zip::File.open(file_fixture("discord_export.zip")) { it.read(name) }
      end
    end
end
