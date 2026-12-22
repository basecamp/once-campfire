require "test_helper"

class Import::SlackTest < ActiveSupport::TestCase
  setup do
    stub_dns_resolution "93.184.216.34"
    stub_request(:get, %r{\Ahttps://avatars\.example\.com/}).to_return(body: file_fixture("moon.jpg").read, headers: { "Content-Type" => "image/jpeg" })
    stub_request(:get, "https://files.slack.com/files-pri/T01-F01/download/notes.txt?t=xoxe-123").to_return(body: "Ship it", headers: { "Content-Type" => "text/plain" })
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
    morning, reply, deploy, notes, file, guest, build = general.messages.ordered.to_a
    assert_equal 7, general.messages.count
    assert_equal [ jason, mira, User.find_by!(name: "Deploybot"), mira, mira ], [ morning, reply, deploy, notes, file ].map(&:creator)
    assert_equal Time.at(1709280000.0001r), morning.created_at

    assert_equal %(<p>Morning <strong>team</strong>, the plan is <a href="https://example.com/plan?a=1&amp;b=2">here</a>. #{mention_html(mira)} can you look? 🎉</p>),
      morning.body.body.to_html
    assert_equal [ [ "👍🏼", mira ], [ ":partyparrot:", jason ], [ ":partyparrot:", mira ] ], morning.boosts.order(:id).map { [ it.content, it.booster ] }
    assert_equal morning.created_at, morning.reload.updated_at

    assert_equal %(<blockquote><div>Morning team, the plan is here. @Mira Lund can you look? 🎉</div></blockquote><cite>Jason <a href="/rooms/#{general.id}/@#{morning.id}">#</a></cite>\n<p>On it <em>now</em></p>),
      reply.body.body.to_html
    assert_equal "<p>Deployed <code>v1.2</code> to production</p>", deploy.body.body.to_html

    assert_equal "Notes from the call", notes.plain_text_body
    assert_equal "Ship it", file.attachment.download
    assert_operator notes.created_at, :<, file.created_at

    assert_equal "Pia Guest", guest.creator.name
    assert guest.creator.deactivated?
    assert_equal "<p>Build finished<br>Build 42<br>All <strong>green</strong></p>", build.body.body.to_html

    leadership = Rooms::Closed.find_by!(name: "leadership")
    assert_equal [ jason, mira ].sort, leadership.users.sort
    assert_equal "Budget is in @here", leadership.messages.sole.plain_text_body

    direct = Rooms::Direct.joins(:messages).merge(Message.where(creator: jason)).find { it.users.sort == [ jason, mira ].sort }
    assert_equal "Saw your note in #design", direct.messages.sole.plain_text_body

    assert_not import.reload.export.attached?
  end

  test "running an import again adds nothing twice" do
    import_slack_export

    assert_no_difference [ -> { User.count }, -> { Room.count }, -> { Message.count }, -> { Boost.count }, -> { Import::Origin.count } ] do
      import_slack_export
    end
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
    assert_equal 7, Rooms::Open.find_by!(name: "general").messages.count
  end

  test "a file that can't be downloaded is named, without Slack's link and its token" do
    stub_request(:get, "https://files.slack.com/files-pri/T01-F01/download/notes.txt?t=xoxe-123").to_return(status: 404)

    import_slack_export

    file = Room.original.messages.ordered.to_a.fifth
    assert_not file.attachment?
    assert_equal "notes.txt couldn't be copied over", file.plain_text_body
    assert_not_includes file.body.body.to_html, "xoxe-123"
  end

  test "what apps write in fields and blocks is kept" do
    section = ->(text) { { type: "section", text: { type: "mrkdwn", text: text } } }
    context = { type: "context", elements: [ { type: "image", image_url: "https://example.com/a.png", alt_text: "Status" }, { type: "mrkdwn", text: "To do" } ] }
    actions = { type: "actions", elements: [ { type: "button", text: { type: "plain_text", text: "View task" } } ] }

    bodies = import_app_messages(
      { text: "", attachments: [ { title: "Error in checkout", text: "Timed out", fallback: "Error in checkout", footer: "acme/shop",
        fields: [ { title: "Environment ", value: "production" }, { title: "", value: "2 events" } ], blocks: nil } ] },
      { text: "", attachments: [ { title: "Pull request opened", fallback: "Opened <https://example.com/2>" } ] },
      { text: "Status changed", attachments: [ { fallback: "[no preview available]", fields: nil, blocks: [ section.("*<https://example.com/1|Fix it>*"), context, actions ] } ] },
      { text: "Only a summary", blocks: [ { type: "header", text: { type: "plain_text", text: "Deployed" } }, { type: "divider" },
        { type: "image", image_url: "https://example.com/a.png", alt_text: "", title: { type: "plain_text", text: "Load" } }, { type: "section", fields: [ { type: "mrkdwn", text: "*Version* 42" } ] } ] })

    assert_equal [ "<p>Error in checkout<br>Timed out<br><strong>Environment</strong><br>production<br>2 events</p><p>acme/shop</p>",
      %(<p>Pull request opened<br>Opened <a href="https://example.com/2">https://example.com/2</a></p>),
      %(<p>Status changed</p><p><strong><a href="https://example.com/1">Fix it</a></strong><br>To do</p>),
      "<p>Deployed<br>Load<br><strong>Version</strong> 42</p>" ], bodies
  end

  test "plain text from apps isn't styled" do
    header = { type: "header", text: { type: "plain_text", text: "&gt; *Not bold* :white_check_mark: ~a~ `b` <@U01>" } }
    section = { type: "section", text: { type: "mrkdwn", text: "&gt; *Bold*" } }

    assert_equal [ "<p>&gt; *Not bold* ✅ ~a~ `b` &lt;@U01&gt;</p><blockquote><strong>Bold</strong></blockquote>", "<p><strong>_id_</strong><br><em>1</em></p>" ], import_app_messages(
      { text: "Summary", blocks: [ header, section ] },
      { text: "", attachments: [ { fields: [ { title: "_id_", value: "_1_" } ] } ] })
  end

  test "a message with blocks that can't be read keeps its text" do
    rich_text = { type: "rich_text", elements: [ { type: "rich_text_section", elements: [ { type: "text", text: "All of it" } ] } ] }

    assert_equal [ "<p>All of it</p>", "<p>Join the call</p>", "<p>No preview</p>" ], import_app_messages(
      { text: "All of it", blocks: [ rich_text ] },
      { text: "Join the call", blocks: [ { type: "header", text: { type: "plain_text", text: "Call" } }, { type: "call" } ] },
      { text: "", attachments: [ { fallback: "No preview", blocks: [ rich_text ] } ] })
  end

  test "link previews aren't added to the message" do
    import_slack_export do |path, content|
      if path == "general/2024-03-01.json"
        content.sub(%("text": "On it _now_"), %("text": "On it _now_", "attachments": [ { "from_url": "https://example.com/plan", "title": "The plan", "text": "A preview" }, { "is_app_unfurl": true, "text": "A preview" } ]))
      else
        content
      end
    end

    assert_not_includes Room.original.messages.ordered.second.body.body.to_html, "A preview"
  end

  private
    def import_slack_export(&edit)
      perform_enqueued_jobs only: ImportJob do
        Import.create!(creator: users(:david), export: { io: StringIO.new(export_zip(&edit)), filename: "slack.zip" })
      end

      Import.last
    end

    def import_app_messages(*messages)
      import_slack_export do |path, content|
        if path == "design/2024-03-02.json"
          messages.map.with_index { |message, index| { type: "message", subtype: "bot_message", username: "CI", ts: "170936650#{index}.000100", **message } }.to_json
        else
          content
        end
      end

      Rooms::Open.find_by!(name: "design").messages.ordered.map { it.body.body.to_html }
    end

    def export_zip
      if block_given?
        Zip::OutputStream.write_buffer do |stream|
          Zip::File.open(file_fixture("slack_export.zip")) do |zip|
            zip.entries.select(&:file?).each do |entry|
              stream.put_next_entry entry.name
              stream.write yield(entry.name, entry.get_input_stream.read)
            end
          end
        end.string
      else
        file_fixture("slack_export.zip").binread
      end
    end

    def mention_html(user)
      ActionText::Attachment.from_attachable(user).to_html
    end
end
