require "test_helper"

class Import::DiscordTest < ActiveSupport::TestCase
  setup do
    stub_dns_resolution "93.184.216.34"
    stub_request(:get, %r{https://cdn.discordapp.com/avatars/}).to_return(body: file_fixture("moon.jpg").read)
  end

  test "imports channels exported with DiscordChatExporter" do
    import = import_discord_export

    assert import.completed?
    assert_equal "discord", import.source
    assert_equal [ 1, 1 ], [ import.rooms_total, import.rooms_imported ]

    mira, otto, ci = User.find_by!(name: "Mira Lund"), User.find_by!(name: "Otto"), User.find_by!(name: "CI")
    assert_nil mira.email_address
    assert mira.avatar.attached?
    assert ci.bot?

    morning, reply, file, build, thread_reply = Rooms::Open.find_by!(name: "general").messages.ordered.to_a
    assert_equal [ mira, otto, otto, ci, otto ], [ morning, reply, file, build, thread_reply ].map(&:creator)
    assert_equal Time.iso8601("2024-03-01T09:01:00Z"), morning.created_at

    morning_html = morning.body.body.to_html
    assert_includes morning_html, "<strong>team</strong>"
    assert_includes morning_html, "snake_case_names"
    assert_equal [ otto ], morning.body.body.attachables
    assert_equal [ [ "👍", otto ], [ ":partyparrot:", mira ] ], morning.boosts.order(:id).map { [ it.content, it.booster ] }

    reply_html = reply.body.body.to_html
    assert_includes reply_html, "<blockquote>"
    assert_includes reply_html, "On it &lt;now&gt;"
    assert_includes reply_html, "<pre>puts 1 &lt; 2</pre>"
    assert_equal "Ship it", file.attachment.download

    assert_includes thread_reply.body.body.to_html, "Morning team"
    assert_includes thread_reply.body.body.to_html, "<blockquote>Quoted</blockquote>"
  end

  test "an upload that isn't an export fails with a reason" do
    import = perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(%({ "hello": "world" })), filename: "export.json" })
    end

    assert import.reload.failed?
    assert_equal "This isn't a Slack or Discord export", import.error
  end

  private
    def import_discord_export
      perform_enqueued_jobs only: ImportJob do
        Import.create!(creator: users(:david), export: { io: file_fixture("imports/discord.zip").open, filename: "discord.zip" })
      end

      Import.last
    end
end
