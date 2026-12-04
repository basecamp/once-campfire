require "net/http"
require "restricted_http/private_network_guard"

# Fetches a file an export links to, such as an attachment on Slack's servers, without following it into the private network.
class Import::Download
  MAX_REDIRECTS = 5
  TIMEOUT = 30.seconds

  def initialize(url)
    @url = URI.parse(url)
  end

  def file
    fetch(@url) do |response|
      if response.is_a?(Net::HTTPOK) && Message.attachment_size_allowed?(response.content_length.to_i)
        Tempfile.new(binmode: true).tap do |file|
          response.read_body { file.write it }
          file.rewind
        end
      end
    end
  rescue URI::Error, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, RestrictedHTTP::Violation, Surfguard::Unresolvable
    nil
  end

  private
    def fetch(url, redirects = 0, &block)
      if url.is_a?(URI::HTTP) && redirects <= MAX_REDIRECTS
        ip = RestrictedHTTP::PrivateNetworkGuard.resolve(url.host)

        Net::HTTP.start(url.host, url.port, nil, ipaddr: ip, use_ssl: url.scheme == "https", open_timeout: TIMEOUT, read_timeout: TIMEOUT, max_retries: 0) do |http|
          http.request Net::HTTP::Get.new(url) do |response|
            if response.is_a?(Net::HTTPRedirection)
              return fetch(URI.join(url, response["location"]), redirects + 1, &block)
            else
              return yield(response)
            end
          end
        end
      end
    end
end
