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

  test "a site that times out three times in a row isn't asked again" do
    gone = stub_request(:get, "https://files.example.com/notes.txt").to_timeout
    timeouts = Hash.new(0)

    5.times { assert_nil download("https://files.example.com/notes.txt", timeouts: timeouts) }
    assert_requested gone, times: 3
  end

  test "a site that answers in between, or sends on to one that doesn't, is asked again" do
    notes = { body: "Ship it", headers: { "Content-Type" => "text/plain" } }
    stub_request(:get, "https://files.example.com/notes.txt").to_timeout.times(2).then.to_return(notes).then.to_timeout.times(2).then.to_return(notes)
    stub_request(:get, "https://files.example.com/moved.txt").to_return(status: 302, headers: { "Location" => "https://gone.example.com/notes.txt" })
    stub_request(:get, "https://gone.example.com/notes.txt").to_timeout
    timeouts = Hash.new(0)

    3.times { assert_nil download("https://files.example.com/moved.txt", timeouts: timeouts) }
    assert_equal [ nil, nil, "Ship it" ] * 2, 6.times.map { download("https://files.example.com/notes.txt", timeouts: timeouts)&.read }
  end

  test "any answer from a site means it's there, a refusal and a redirect included" do
    stub_request(:get, "https://files.example.com/gone.txt").to_return(status: 404)
    stub_request(:get, "https://files.example.com/moved.txt").to_return(status: 302, headers: { "Location" => "https://cdn.example.com/notes.txt" })
    stub_request(:get, "https://cdn.example.com/notes.txt").to_return(body: "Ship it", headers: { "Content-Type" => "text/plain" })
    slow = stub_request(:get, "https://files.example.com/slow.txt").to_timeout
    timeouts = Hash.new(0)

    %w[ slow slow gone slow slow moved slow slow ].each { download("https://files.example.com/#{it}.txt", timeouts: timeouts) }
    assert_requested slow, times: 6
    assert_equal({ "files.example.com" => 2 }, timeouts)
  end

  test "a link that isn't a URL leaves the file out" do
    assert_nil Import::Download.new("not a url at all", name: "notes.txt").file
    assert_nil Import::Download.new(nil, name: "notes.txt").file
  end

  private
    def download(url, **options)
      Import::Download.new(url, name: File.basename(URI.parse(url).path), **options).file
    end
end
