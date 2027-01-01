require "test_helper"

class Import::WriterTest < ActiveSupport::TestCase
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
    def import_files(contents)
      fetched = []

      files = contents.map do |name, content|
        Import::Writer::Upload.new(name: name, fetch: -> { fetched << name; content && StringIO.new(content) })
      end
      # As an import does, so only what it says was updated counts as such
      Message.no_touching do
        @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: Time.utc(2024, 3, 1, 9, 0, 0, 100), html: "<p>Hello</p>", files: files)
      end

      fetched
    end

    def imported
      rooms(:hq).messages.where(created_at: Time.utc(2024, 3, 1).all_day).ordered.to_a
    end
end
