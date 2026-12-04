require "test_helper"

class Import::DownloadTest < ActiveSupport::TestCase
  setup do
    stub_dns_resolution "93.184.216.34"
  end

  test "downloads a file, following redirects" do
    stub_request(:get, "https://files.example.com/notes.txt").to_return(status: 302, headers: { "Location" => "/stored/notes.txt" })
    stub_request(:get, "https://files.example.com/stored/notes.txt").to_return(body: "Ship it", headers: { "Content-Type" => "text/plain" })

    assert_equal "Ship it", download("https://files.example.com/notes.txt").read
  end

  test "refuses addresses on the private network" do
    stub_dns_resolution "10.0.0.1"

    assert_nil download("https://files.example.com/notes.txt")
  end

  test "stops at the attachment limit, with or without a Content-Length" do
    stub_request(:get, "https://files.example.com/notes.txt").to_return(body: "x" * 2.kilobytes, headers: { "Content-Type" => "text/plain" })

    with_max_attachment_size 1.kilobyte do
      assert_nil download("https://files.example.com/notes.txt")
    end
  end

  test "a sign-in page in place of the file is refused" do
    stub_request(:get, "https://files.example.com/notes.txt").to_return(body: "<html>Sign in</html>", headers: { "Content-Type" => "text/html" })

    assert_nil download("https://files.example.com/notes.txt")
  end

  test "a connection that drops leaves the file out" do
    stub_request(:get, "https://files.example.com/notes.txt").to_raise(EOFError)

    assert_nil download("https://files.example.com/notes.txt")
  end

  test "a link that isn't a URL leaves the file out" do
    assert_nil Import::Download.new("not a url at all", name: "notes.txt").file
    assert_nil Import::Download.new(nil, name: "notes.txt").file
  end

  private
    def download(url)
      Import::Download.new(url, name: File.basename(URI.parse(url).path)).file
    end
end
