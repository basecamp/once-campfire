require "net/http"
require "uri"
require "restricted_http/private_network_guard"

class Webhook < ApplicationRecord
  ENDPOINT_TIMEOUT = 7.seconds

  belongs_to :user

  def deliver(message)
    post(payload(message)).tap do |response|
      if text = extract_text_from(response)
        receive_text_reply_to(message.room, text: text)
      elsif replied_with_too_large_file?(response)
        receive_text_reply_to message.room, text: "Failed to respond with a file larger than #{Message.human_max_attachment_size}"
      elsif attachment = extract_attachment_from(response)
        receive_attachment_reply_to(message.room, attachment: attachment)
      end
    end
  rescue Net::OpenTimeout, Net::ReadTimeout, IO::TimeoutError
    receive_text_reply_to message.room, text: "Failed to respond within #{ENDPOINT_TIMEOUT} seconds"
  rescue SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, RestrictedHTTP::Violation => error
    Rails.logger.warn "Failed to reach the webhook of bot #{user_id}: #{error.class}: #{error.message}"
    receive_text_reply_to message.room, text: "Failed to respond"
  end

  private
    def post(payload)
      http.request \
        Net::HTTP::Post.new(uri, "Content-Type" => "application/json").tap { |request| request.body = payload }
    end

    # Private addresses are allowed, unlike Opengraph::Fetch: only an administrator sets this URL,
    # and operators legitimately point bots at their own internal services.
    def http
      Net::HTTP.new(uri.host, uri.port, nil).tap do |http|
        http.ipaddr = RestrictedHTTP::PrivateNetworkGuard.resolve_undenied(uri.hostname, uri.port, timeout: ENDPOINT_TIMEOUT)
        http.use_ssl = (uri.scheme == "https")
        http.open_timeout = ENDPOINT_TIMEOUT
        http.read_timeout = ENDPOINT_TIMEOUT
      end
    end

    def uri
      @uri ||= URI(url)
    end

    def payload(message)
      {
        user:    { id: message.creator.id, name: message.creator.name },
        room:    { id: message.room.id, name: message.room.name, path: room_bot_messages_path(message), api_path: room_bot_api_messages_path(message) },
        message: { id: message.id, body: { html: message.body.body, plain: without_recipient_mentions(message.plain_text_body) }, path: message_path(message) }
      }.to_json
    end

    def message_path(message)
      Rails.application.routes.url_helpers.room_at_message_path(message.room, message)
    end

    def room_bot_messages_path(message)
      Rails.application.routes.url_helpers.room_bot_messages_path(message.room, user.bot_key)
    end

    def room_bot_api_messages_path(message)
      Rails.application.routes.url_helpers.room_bot_api_messages_path(message.room)
    end

    # A bot that answers later, through its messages URL, still acknowledges the webhook, often with an empty body
    # that's labeled text/html anyway, as Rails' head :ok is. Nothing to post then. The bytes are checked, so a body
    # that isn't valid UTF-8 gets as far as it did.
    def replied?(response)
      response.code == "200" && response.body.to_s.b.present?
    end

    def extract_text_from(response)
      if replied?(response) && response.content_type.in?(%w[ text/html text/plain ])
        text = String.new(response.body).force_encoding("UTF-8")
        text.valid_encoding? ? text : convert_to_utf8(text, response.type_params["charset"]&.delete('"'))
      end
    end

    # Text that isn't UTF-8 and doesn't say what it is, in a way Ruby knows, is most likely Windows-1252
    def convert_to_utf8(text, charset)
      text.encode("UTF-8", charset || "Windows-1252", invalid: :replace, undef: :replace)
    rescue Encoding::ConverterNotFoundError
      text.encode("UTF-8", "Windows-1252", invalid: :replace, undef: :replace)
    end

    def receive_text_reply_to(room, text:)
      room.messages.create!(body: text, creator: user).broadcast_create
    end

    def replied_with_too_large_file?(response)
      replied?(response) && !Message.attachment_size_allowed?(response.body.bytesize)
    end

    def extract_attachment_from(response)
      if replied?(response) && response.content_type && mime_type = Mime::Type.lookup(response.content_type)
        ActiveStorage::Blob.create_and_upload! \
          io: StringIO.new(response.body), filename: "attachment.#{mime_type.symbol}", content_type: mime_type.to_s
      end
    end

    def receive_attachment_reply_to(room, attachment:)
      room.messages.create_with_attachment!(attachment: attachment, creator: user).broadcast_create
    end

    def without_recipient_mentions(body)
      body \
        .gsub(user.attachable_plain_text_representation(nil), "") # Remove mentions of the recipient user
        .gsub(/\A\p{Space}+|\p{Space}+\z/, "") # Remove leading and trailing whitespace uncluding unicode spaces
    end
end
