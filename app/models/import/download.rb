require "net/http"
require "restricted_http/private_network_guard"

# Fetches a file an export links to without following it into the private network. A file that can't be fetched is
# left out rather than stopping the import.
class Import::Download
  MAX_REDIRECTS = 5
  TIMEOUT = 30.seconds
  DEADLINE = 5.minutes

  class Refused < StandardError; end

  def initialize(url, name:)
    @url = URI.parse(url)
    @name = name
  end

  def file
    fetch(@url, redirects: 0, deadline: DEADLINE.from_now)
  rescue => error
    Rails.logger.warn "Couldn't download #{@name} for an import: #{error.class} #{error.message}"
    nil
  end

  private
    def fetch(url, redirects:, deadline:)
      raise Refused, "not an http URL" unless url.is_a?(URI::HTTP)
      raise Refused, "too many redirects" if redirects > MAX_REDIRECTS

      Net::HTTP.start(url.host, url.port, nil, ipaddr: RestrictedHTTP::PrivateNetworkGuard.resolve(url.host), use_ssl: url.scheme == "https",
          open_timeout: TIMEOUT, read_timeout: TIMEOUT, write_timeout: TIMEOUT, max_retries: 0) do |http|
        http.request Net::HTTP::Get.new(url) do |response|
          if response.is_a?(Net::HTTPRedirection)
            return fetch(URI.join(url, response["location"]), redirects: redirects + 1, deadline: deadline)
          else
            return save(response, deadline: deadline)
          end
        end
      end
    end

    def save(response, deadline:)
      raise Refused, "status #{response.code}" unless response.is_a?(Net::HTTPOK)
      raise Refused, "a sign-in page instead of the file" if sign_in_page?(response)

      Tempfile.new(binmode: true).tap do |file|
        response.read_body do |chunk|
          file.write chunk
          raise Refused, "larger than the attachment limit" unless Message.attachment_size_allowed?(file.size)
          raise Refused, "took too long" if Time.current > deadline
        end

        file.rewind
      end
    end

    # A Slack link whose token has expired answers with its sign-in page
    def sign_in_page?(response)
      response.content_type == "text/html" && !@name.match?(/\.html?\z/i)
    end
end
