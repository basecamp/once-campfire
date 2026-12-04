require "test_helper"

class Import::SlackTest < ActiveSupport::TestCase
  setup do
    stub_dns_resolution "93.184.216.34"
    stub_request(:get, "https://avatars.example.com/mira_192.png").to_return(body: file_fixture("moon.jpg").read)
    stub_request(:get, "https://files.slack.com/files-pri/T01-F01/download/notes.txt?t=xoxe-123").to_return(body: "Ship it")
  end

  test "imports people, rooms and messages from a Slack export" do
    import = import_slack_export

    assert import.completed?
    assert_equal "slack", import.source
    assert_equal [ 4, 4 ], [ import.rooms_total, import.rooms_imported ]

    jason, mira, otto = users(:jason), User.find_by!(name: "Mira Lund"), User.find_by!(name: "Otto Berg")
    assert_equal "mira@example.com", mira.email_address
    assert_nil mira.password_digest
    assert mira.avatar.attached?
    assert otto.deactivated?
    assert User.find_by!(name: "Deploybot").bot?

    general = Room.original
    morning, reply, deploy, notes, file = general.messages.ordered.to_a
    assert_equal 5, general.messages.count
    assert_equal [ jason, mira, User.find_by!(name: "Deploybot"), mira, mira ], [ morning, reply, deploy, notes, file ].map(&:creator)
    assert_equal Time.at(1709280000.0001r), morning.created_at

    morning_html = morning.body.body.to_html
    assert_includes morning_html, "<strong>team</strong>"
    assert_includes morning_html, %(<a href="https://example.com/plan?a=1&amp;b=2">here</a>)
    assert_includes morning_html, "🎉"
    assert_equal [ mira ], morning.body.body.attachables
    assert_equal [ [ "👍🏼", mira ], [ ":partyparrot:", jason ], [ ":partyparrot:", mira ] ], morning.boosts.order(:id).map { [ it.content, it.booster ] }

    assert_includes reply.body.body.to_html, "<blockquote>"
    assert_includes reply.body.body.to_html, "<em>now</em>"
    assert_includes deploy.body.body.to_html, "<code>v1.2</code>"
    assert_equal "Ship it", file.attachment.download

    design = Rooms::Open.find_by!(name: "design").messages.sole.body.body.to_html
    assert_includes design, "<pre>def ship\n  true\nend</pre>"
    assert_includes design, "<blockquote>Simple beats clever</blockquote>"
    assert_includes design, "<s>mostly</s>"

    leadership = Rooms::Closed.find_by!(name: "leadership")
    assert_equal [ jason, mira ].sort, leadership.users.sort
    assert_equal "Budget is in @here", leadership.messages.sole.plain_text_body

    direct = Rooms::Direct.joins(:messages).merge(Message.where(creator: jason)).find { it.users.sort == [ jason, mira ].sort }
    assert_equal "Saw your note in #design", direct.messages.sole.plain_text_body
  end

  test "imported messages don't notify or mark rooms unread" do
    assert_no_enqueued_jobs only: Room::PushMessageJob do
      import_slack_export
    end

    assert Membership.where(room: Room.where(name: %w[ design leadership ]).or(Room.where(id: Room.original))).where.not(unread_at: nil).none?
  end

  test "the first room takes in Slack's general channel only while it's empty" do
    original = Room.original
    original.messages.create!(creator: users(:david), body: "First!")

    import_slack_export

    assert_equal 1, original.messages.count
    assert_equal 5, Rooms::Open.find_by!(name: "general").messages.count
  end

  test "a file that can't be downloaded is named, without Slack's link and its token" do
    stub_request(:get, "https://files.slack.com/files-pri/T01-F01/download/notes.txt?t=xoxe-123").to_return(status: 404)

    import_slack_export

    file = Room.original.messages.ordered.last
    assert_not file.attachment?
    assert_equal "notes.txt couldn't be copied over", file.plain_text_body
    assert_not_includes file.body.body.to_html, "xoxe-123"
  end

  private
    def import_slack_export
      perform_enqueued_jobs only: ImportJob do
        Import.create!(creator: users(:david), export: { io: file_fixture("imports/slack.zip").open, filename: "slack.zip" })
      end

      Import.last
    end
end
