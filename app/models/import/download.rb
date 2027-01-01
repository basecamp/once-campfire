require "net/http"
require "restricted_http/private_network_guard"

# Fetches a file an export links to without following it into the private network. A file that can't be fetched is
# left out rather than stopping the import.
class Import::Download
  MAX_REDIRECTS = 5
  TIMEOUT = 30.seconds
  DEADLINE = 5.minutes
  MAX_TIMEOUTS = 3

  class Refused < StandardError; end

  # Downloads that share their timeouts, counted by host, stop asking one that had some in a row
  def initialize(url, name:, timeouts: Hash.new(0))
    @url, @name, @timeouts = url, name, timeouts
  end

  # One deadline for everything the link leads to: DNS lookups, redirects and the body
  def file
    Timeout.timeout(DEADLINE) { fetch(URI.parse(@url), redirects: 0) }
  rescue => error
    Rails.logger.warn "Couldn't download #{@name} for an import: #{error.class} #{error.message}"
    nil
  end

  private
    def fetch(url, redirects:)
      raise Refused, "not an http URL" unless url.is_a?(URI::HTTP)
      raise Refused, "too many redirects" if redirects > MAX_REDIRECTS
      raise Refused, "#{url.hostname} didn't answer before" if @timeouts[url.hostname] >= MAX_TIMEOUTS

      answer = counting_timeouts(url.hostname) { get(url) }
      answer.is_a?(URI) ? fetch(answer, redirects: redirects + 1) : answer
    end

    # Only those in a row count, so any answer, a refusal too, starts again from none
    def counting_timeouts(host)
      timeouts = @timeouts.delete(host).to_i
      yield
    rescue Timeout::Error => error
      @timeouts[host] = timeouts + 1
      raise Refused, "#{host} timed out: #{error.message}"
    end

    # The file, or the address it moved to
    def get(url)
      Net::HTTP.start(url.hostname, url.port, nil, ipaddr: RestrictedHTTP::PrivateNetworkGuard.resolve(url.hostname), use_ssl: url.scheme == "https",
          open_timeout: TIMEOUT, read_timeout: TIMEOUT, write_timeout: TIMEOUT, max_retries: 0) do |http|
        http.request Net::HTTP::Get.new(url) do |response|
          if response.is_a?(Net::HTTPRedirection)
            return URI.join(url, response["location"])
          else
            return save(response)
          end
        end
      end
    end

    def save(response)
      raise Refused, "status #{response.code}" unless response.is_a?(Net::HTTPOK)
      raise Refused, "a sign-in page instead of the file" if sign_in_page?(response)

      file = Tempfile.new(binmode: true)

      response.read_body do |chunk|
        file.write chunk
        raise Refused, "larger than the attachment limit" unless Message.attachment_size_allowed?(file.size)
      end

      file.tap(&:rewind)
    rescue
      file&.close!
      raise
    end

    # A Slack link whose token has expired answers with its sign-in page
    def sign_in_page?(response)
      response.content_type == "text/html" && !@name.match?(/\.html?\z/i)
    end
end
