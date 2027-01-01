require "test_helper"

class Import::WriterTest < ActiveSupport::TestCase
  IMPORTED_AT = Time.utc(2024, 3, 1, 9, 0, 0, 100)

  setup do
    @writer = Import::Writer.new(rooms(:hq), import: imports(:discord))
  end

  test "writes a message once, however often it's written" do
    assert_difference -> { Message.count }, +1 do
      2.times { @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "<p>Hello</p>") }
    end
  end

  test "a reply quotes the message it answers, and files follow their text" do
    @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "<p>Hello</p>")
    @writer.write(key: "slack/message/C01/2", creator: users(:david), created_at: 1.year.ago + 1.minute, html: "<p>Hi</p>",
      reply_to: "slack/message/C01/1", files: [ Import::Writer::Upload.new(name: "notes.txt", fetch: -> { StringIO.new("Ship it") }) ])

    reply, file = rooms(:hq).messages.where(created_at: ..1.month.ago).order(:created_at).last(2)
    assert_includes reply.body.body.to_html, "<blockquote><div>Hello</div></blockquote>"
    assert_equal "Ship it", file.attachment.download
    assert_operator reply.created_at, :<, file.created_at
  end

  test "a file that couldn't be copied comes with a later import" do
    import_files({ "Q&A v2.txt" => nil })
    text, file = imported
    assert_equal "Q&A v2.txt couldn't be copied over", file.plain_text_body

    assert_no_difference -> { Message.count } do
      import_files({ "Q&A v2.txt" => "Ship it" })
    end

    assert_equal [ text, file ], imported
    assert_includes rooms(:hq).messages.page_updated_since(1.minute.ago), file
    assert_equal [ "Q&A v2.txt", "Ship it" ], imported.last.then { [ it.attachment.filename.to_s, it.attachment.download ] }
    assert_equal [ file ], Message.search("v2")
    assert_empty Message.search("copied")
  end

  test "importing again fetches only the files that are missing" do
    import_files({ "a.txt" => "A", "b.txt" => nil, "c.txt" => nil, "d.txt" => nil })
    *, edited, deleted = imported
    edited.update!(body: "Ask Jason for it")
    deleted.destroy

    assert_equal [ "b.txt" ], import_files({ "a.txt" => "Another", "b.txt" => nil, "c.txt" => "C", "d.txt" => "D" })
    assert_equal [ "Hello", "a.txt", "b.txt couldn't be copied over", "Ask Jason for it" ], imported.map(&:plain_text_body)
  end

  test "a line that's edited, deleted or given a file while its own is fetched is left alone" do
    import_files({ "a.txt" => nil, "b.txt" => nil, "c.txt" => nil })
    _, edited, deleted, given = imported

    import_files({ "a.txt" => "A", "b.txt" => "B", "c.txt" => "C" }) do |name|
      case name
      when "a.txt" then Message.find(edited.id).update!(body: "Ask Jason for it")
      when "b.txt" then Message.find(deleted.id).destroy
      when "c.txt" then Message.find(given.id).update!(attachment: { io: StringIO.new("From Jason"), filename: "c.txt" })
      end
    end

    assert_equal [ "Hello", "Ask Jason for it", "c.txt couldn't be copied over" ], imported.map { it.body.to_plain_text }
    assert_equal "From Jason", imported.last.attachment.download
    assert_empty import_files({ "a.txt" => "A", "b.txt" => "B", "c.txt" => "C" })
  end

  test "files missing from messages sent a moment apart each go to their own" do
    import_files({ "a.txt" => "A", "b.txt" => nil })
    import_files({ "c.txt" => nil }, key: "slack/message/C01/2", created_at: IMPORTED_AT + 0.001)

    import_files({ "c.txt" => "C" }, key: "slack/message/C01/2", created_at: IMPORTED_AT + 0.001)
    assert_equal [ "a.txt", "b.txt couldn't be copied over", "c.txt" ], imported.map(&:plain_text_body).grep(/txt/).sort
  end

  test "a missing file that turns out to be over the limit stays missing" do
    import_files({ "notes.txt" => nil })
    with_max_attachment_size(3.bytes) { import_files({ "notes.txt" => "Ship it" }) }

    assert_equal [ "Hello", "notes.txt couldn't be copied over" ], imported.map(&:plain_text_body)
  end

  test "a message with nothing in it is left out" do
    assert_no_difference -> { Message.count } do
      @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "")
    end
  end

  private
    def import_files(contents, key: "slack/message/C01/1", created_at: IMPORTED_AT)
      fetched = []

      files = contents.map do |name, content|
        fetch = -> do
          fetched << name
          yield name if block_given?
          content && StringIO.new(content)
        end

        Import::Writer::Upload.new(name: name, fetch: fetch)
      end
      # As an import does, so only what it says was updated counts as such
      Message.no_touching do
        @writer.write(key: key, creator: users(:jason), created_at: created_at, html: "<p>Hello</p>", files: files)
      end

      fetched
    end

    def imported
      rooms(:hq).messages.where(created_at: IMPORTED_AT.all_day).ordered.to_a
    end
end
