require "test_helper"

class Import::ArchiveTest < ActiveSupport::TestCase
  test "reads a zip, leaving out the files macOS adds" do
    with_zip("users.json" => "[]", "general/2024-03-01.json" => "[]", "__MACOSX/._users.json" => "junk", ".DS_Store" => "junk") do |archive|
      assert_equal [ "general/2024-03-01.json", "users.json" ], archive.json_paths
      assert_equal [], archive.json("users.json")
      assert_not archive.exist?("__MACOSX/._users.json")
    end
  end

  test "an export zipped again inside its folder reads as if it weren't" do
    with_zip("Slack export/users.json" => "[]", "Slack export/general/2024-03-01.json" => "[]") do |archive|
      assert_equal [ "general/2024-03-01.json", "users.json" ], archive.json_paths
    end
  end

  test "names with accents are read however the zip wrote them" do
    name = "opinião/①.json"

    { "Slack" => name, "Windows" => "opinião".encode("CP850").b + "/①.json".b, "macOS" => name.unicode_normalize(:nfd) }.each do |writer, written|
      with_zip(written => "[]", "users.json" => "[]") do |archive|
        assert_equal [ name, "users.json" ], archive.json_paths, writer
        assert_equal [], archive.json(name), writer
      end
    end
  end

  test "a single JSON file" do
    Tempfile.create([ "export", ".json" ]) do |file|
      file.write(%({ "channel": {} }))
      file.flush

      Import::Archive.open(file.path) do |archive|
        assert_equal [ "export.json" ], archive.json_paths
        assert_equal({ "channel" => {} }, archive.json("export.json"))
      end
    end
  end

  test "a file that unpacks larger than the limit isn't read" do
    megabyte = " " * 1.megabyte
    bomb = Zip::OutputStream.write_buffer do |zip|
      zip.put_next_entry("users.json")
      (Import::Archive::MAX_FILE_SIZE / 1.megabyte + 1).times { zip.write(megabyte) }
    end

    Tempfile.create([ "bomb", ".zip" ]) do |file|
      file.binmode
      file.write(bomb.string)
      file.flush

      Import::Archive.open(file.path) do |archive|
        assert_raises(Import::TooLarge) { archive.read("users.json") }
        assert_raises(Import::TooLarge) { archive.json("users.json") }
      end

      # The same one, claiming to unpack to nothing
      size = Import::Archive::MAX_FILE_SIZE + 1.megabyte
      File.binwrite file.path, bomb.string.b.gsub([ size ].pack("V"), [ 0 ].pack("V"))

      Import::Archive.open(file.path) do |archive|
        assert_equal 0, archive.size("users.json")
        assert_raises(Import::TooLarge) { archive.json("users.json") }
      end
    end
  end

  test "a damaged file inside the zip is unreadable" do
    zip = Zip::OutputStream.write_buffer { |stream| stream.put_next_entry("users.json"); stream.write(%(["#{SecureRandom.hex(2000)}"])) }.string
    damaged = zip.sub(/(?<=users\.json).{40}/m) { |data| data.reverse }

    Tempfile.create([ "export", ".zip" ]) do |file|
      file.binmode
      file.write(damaged)
      file.flush

      Import::Archive.open(file.path) do |archive|
        assert_raises(Import::Unreadable) { archive.read("users.json") }
      end
    end
  end

  test "invalid JSON is unreadable" do
    # Cut short, or with something else after it: right there, or in the next piece
    [ "{", "[] []", "[]#{" " * 1.megabyte}[]", "[]#{" " * 1.megabyte}null" ].each do |content|
      with_zip("users.json" => content) do |archive|
        assert_raises(Import::Unreadable) { archive.json("users.json") }
      end
    end
  end

  test "JSON larger than the pieces it's read in, with a block that replaces its values" do
    # One byte and then letters of two, so the end of a piece falls inside a letter
    names = [ "x" + "ë" * 600_000, *Array.new(1_000) { "Zoë #{it}" } ]

    with_zip("users.json" => names.map { { name: it } }.to_json) do |archive|
      assert_equal names, archive.json("users.json") { it.is_a?(Hash) ? it["name"] : it }
    end
  end

  private
    def with_zip(files)
      Tempfile.create([ "export", ".zip" ]) do |file|
        file.binmode
        file.write(Zip::OutputStream.write_buffer { |zip| files.each { |name, content| zip.put_next_entry(name); zip.write(content) } }.string)
        file.flush

        Import::Archive.open(file.path) { yield it }
      end
    end
end
