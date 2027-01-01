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

  test "apps that don't say their name, and Slackbot, aren't taken for people" do
    import_slack_export do |path, content|
      content
        .sub(%("subtype": "bot_message", "username": "Deploybot", ), "")
        .sub(%("username": "CI", ), "")
        .sub(%("user": "U03"), %("user": "USLACKBOT"))
    end

    messages = Message.where(room: [ Room.original, Rooms::Open.find_by!(name: "design") ]).ordered.to_a
    deploy, reminder, build = messages.values_at(2, -2, -1).map(&:creator)

    assert_equal [ "Slack app B01", "Slack app B02", "Slackbot" ], [ deploy, build, reminder ].map(&:name)
    assert [ deploy, build, reminder ].all?(&:bot?)
  end

  test "running an import again adds nothing twice" do
    import_slack_export

    assert_no_difference [ -> { User.count }, -> { Room.count }, -> { Message.count }, -> { Boost.count }, -> { Import::Origin.count } ] do
      import_slack_export
    end
  end

  test "a channel with accents in its name keeps its messages" do
    zip = Zip::OutputStream.write_buffer do |stream|
      stream.put_next_entry "users.json"
      stream.write "[]"
      stream.put_next_entry "channels.json"
      stream.write %([ { "id": "C01", "name": "général" }, { "id": "C02", "name": "#{"créa".unicode_normalize(:nfd)}" } ])
      stream.put_next_entry "général/2024-03-01.json"
      stream.write %([ { "type": "message", "user": "U01", "text": "Bonjour", "ts": "1709280000.000100" } ])
      stream.put_next_entry "créa/2024-03-01.json"
      stream.write %([ { "type": "message", "user": "U01", "text": "Salut", "ts": "1709280060.000100" } ])
    end

    perform_enqueued_jobs only: ImportJob do
      Import.create!(creator: users(:david), export: { io: StringIO.new(zip.string), filename: "slack.zip" })
    end

    assert_equal %w[ Bonjour Salut ], Rooms::Open.last(2).map { it.messages.sole.plain_text_body }
  end

  test "imported messages don't notify or mark rooms unread" do
    assert_no_enqueued_jobs only: Room::PushMessageJob do
      import_slack_export
    end

    assert Membership.where(room: Room.where(name: %w[ design leadership ]).or(Room.where(id: Room.original))).where.not(unread_at: nil).none?
  end

  test "files kept outside Slack are linked to, unless the message does already" do
    budget = { mode: "external", external_type: "gdrive", title: "Budget", url_private: "https://drive.google.com/open?usp=drive_web&id=1#gid=2" }
    upload = { name: "notes.txt", url_private_download: "https://files.slack.com/files-pri/T01-F01/download/notes.txt?t=xoxe-123" }

    import_slack_export do |path, content|
      if path == "design/2024-03-02.json"
        [ { text: "", files: [ budget ] }, { text: "See <https://drive.google.com/open?usp=sharing&amp;id=1|this>", files: [ upload, budget ] },
          { text: "Not <https://drive.google.com/open?id=12>", files: [ budget ] },
          { text: "", files: [ { **budget, url_private: "javascript:alert(1)" }, { **budget, title: "Plan", url_private: nil } ] } ]
          .map.with_index { |message, index| { type: "message", user: "U02", ts: "170936650#{index}.000100", **message } }.to_json
      else
        content
      end
    end

    link, text, file, other_text, other_link, *missing = Rooms::Open.find_by!(name: "design").messages.ordered.to_a
    assert_equal [ %(<p><a href="https://drive.google.com/open?usp=drive_web&amp;id=1#gid=2">Budget</a></p>) ] * 2, [ link, other_link ].map { it.body.body.to_html.strip }
    assert_equal [ "See this", "Not https://drive.google.com/open?id=12" ], [ text, other_text ].map(&:plain_text_body)
    assert_equal "notes.txt", file.attachment.filename.to_s
    assert_equal [ "Budget couldn't be copied over", "Plan couldn't be copied over" ], missing.map(&:plain_text_body)
  end

  test "pictures apps post come over, or are linked to when they're gone" do
    stub_request(:get, "https://example.com/chart.png?size=2").to_return(body: file_fixture("moon.jpg").read, headers: { "Content-Type" => "image/png" })
    stub_request(:get, "https://example.com/gone.gif").to_return(status: 404)

    chart = { type: "image", image_url: "https://example.com/chart.png?size=2", alt_text: "Chart" }
    import_app_messages(
      { text: "", attachments: [ { title: "Load", image_url: "https://example.com/chart.png?size=2", blocks: [ chart ] } ] },
      { text: "", blocks: [ chart ] },
      { text: "", attachments: [ { image_url: "https://example.com/gone.gif" }, { image_url: "" } ] },
      { text: "See https://example.com", attachments: [ { from_url: "https://example.com", title: "A preview", image_url: "https://example.com/preview.png" } ] })

    title, picture, block_picture, link, text = Rooms::Open.find_by!(name: "design").messages.ordered.to_a
    assert_equal [ "Load", "See https://example.com" ], [ title, text ].map(&:plain_text_body)
    assert_equal [ "chart.png" ] * 2, [ picture, block_picture ].map { it.attachment.filename.to_s }
    assert_equal %(<p><a href="https://example.com/gone.gif">gone.gif</a></p>), link.body.body.to_html.strip
  end

  test "a site that doesn't answer isn't asked for every picture" do
    gone = stub_request(:get, %r{\Ahttps://gone\.example\.com/}).to_timeout
    stub_request(:get, "https://example.com/chart.png").to_return(body: file_fixture("moon.jpg").read, headers: { "Content-Type" => "image/png" })

    urls = [ *5.times.map { "https://gone.example.com/#{it}.png" }, "https://example.com/chart.png" ]
    import_app_messages(*urls.map { { text: "", attachments: [ { image_url: it } ] } })

    assert_requested gone, times: Import::Download::MAX_TIMEOUTS
    *links, picture = Rooms::Open.find_by!(name: "design").messages.ordered.to_a
    assert_equal 5.times.map { "#{it}.png" }, links.map { it.plain_text_body.strip[/\d\.png/] }
    assert_equal "chart.png", picture.attachment.filename.to_s
  end

  test "the first room takes in Slack's general channel only while it's empty" do
    original = Room.original
    original.messages.create!(creator: users(:david), body: "First!")

    import_slack_export

    assert_equal 1, original.messages.count
    assert_equal 7, Rooms::Open.find_by!(name: "general").messages.count
  end

  { "closed" => Rooms::Closed, "direct" => Rooms::Direct }.each do |kind, type|
    test "Slack's general channel doesn't go in a first room that's #{kind}" do
      Room.original.becomes!(type).save!

      import_slack_export

      assert Room.original.messages.none?
      assert_equal 7, Rooms::Open.find_by!(name: "general").messages.count
    end
  end

  test "Slack's general channel gets a room of its own when there are no rooms yet" do
    Room.destroy_all

    import_slack_export

    assert_equal 7, Rooms::Open.find_by!(name: "general").messages.count
  end

  test "Slack's general channel doesn't go in the room of another channel" do
    Room.destroy_all

    import_slack_export do |path, content|
      case path
      when "channels.json" then JSON.parse(content).reverse.to_json
      when "design/2024-03-02.json" then "[]"
      else content
      end
    end

    assert Rooms::Open.find_by!(name: "design").messages.none?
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
    stub_request(:get, "https://example.com/a.png").to_return(status: 404)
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
      "<p>Deployed<br>Load<br><strong>Version</strong> 42</p>", %(<p><a href="https://example.com/a.png">a.png</a></p>) ], bodies.map(&:strip)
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

  test "messages shared from another channel are quoted, with or without a comment" do
    share = { from_url: "https://acme.slack.com/archives/C01/p1709280000000100", is_msg_unfurl: true, is_share: true, author_name: "Otto <b>", text: "Simple beats *clever*", footer: "Posted in #general" }
    file = { name: "notes.txt", url_private_download: "https://files.slack.com/files-pri/T01-F01/download/notes.txt?t=xoxe-123" }

    import_slack_export do |path, content|
      if path == "design/2024-03-02.json"
        [ { text: "", attachments: [ share ] }, { text: "See this", attachments: [ share.except(:author_name).merge(author_subname: "Otto <b>"), share.except(:is_share) ] },
          { text: "", attachments: [ { **share.except(:author_name), title: "The plan", text: "", files: [ file ] } ] },
          { text: "", attachments: [ share.except(:from_url, :footer).merge(files: [ file ]) ] } ]
          .map.with_index { |message, index| { type: "message", user: "U02", ts: "170936650#{index}.000100", **message } }.to_json
      else
        content
      end
    end

    without_comment, with_comment, shared_link, shared_file, without_link, file_without_link = Rooms::Open.find_by!(name: "design").messages.ordered.to_a
    quote = "<blockquote><p>Simple beats <strong>clever</strong></p></blockquote><cite>Otto &lt;b&gt;</cite>"

    assert_equal quote, without_comment.body.body.to_html
    assert_equal "<p>See this</p>#{quote}", with_comment.body.body.to_html
    assert_equal "<blockquote><p>The plan</p></blockquote>", shared_link.body.body.to_html
    assert_equal [ "Ship it", "Ship it" ], [ shared_file, file_without_link ].map { it.attachment.download }
    assert_equal "<p>Simple beats <strong>clever</strong></p>", without_link.body.body.to_html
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

      Rooms::Open.find_by!(name: "design").messages.ordered.map { it.body.body&.to_html }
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
