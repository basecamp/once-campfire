# Writes messages from an export into a room, back-dated and without the notifications a new message sends.
class Import::Writer
  include Rails.application.routes.url_helpers

  Upload = Data.define(:name, :io, :url)

  def initialize(room)
    @room = room
  end

  # Campfire has no threads, so a reply starts with a quote of the message it answers, as replying in Campfire does.
  def write(creator:, created_at:, html:, reply_to: nil, files: [], reactions: {})
    messages = []
    html = quote(reply_to) + html.to_s if reply_to

    if html.present?
      messages << create(creator: creator, created_at: created_at, body: html)
    end

    files.each.with_index(1) do |file, offset|
      messages << attach(file, creator: creator, created_at: created_at + offset.seconds / 1000)
    end

    boost messages.first, reactions if messages.any?
    messages.first
  end

  private
    def quote(message)
      quoted = helpers.simple_format(message.plain_text_body, {}, wrapper_tag: "div")
      link = helpers.tag.a("#", href: room_at_message_path(@room, message))
      "<blockquote>#{quoted}</blockquote><cite>#{ERB::Util.h(message.creator.name)} #{link}</cite>"
    end

    def create(**attributes)
      @room.messages.create!(**attributes, updated_at: attributes[:created_at], imported: true)
    end

    def attach(file, creator:, created_at:)
      if file.io && Message.attachment_size_allowed?(file.io.size)
        Message.create_with_attachment!(room: @room, creator: creator, created_at: created_at, updated_at: created_at, imported: true,
          attachment: { io: file.io, filename: file.name })
      else
        create creator: creator, created_at: created_at, body: helpers.tag.p(helpers.tag.a(file.name, href: file.url))
      end
    end

    def boost(message, reactions)
      reactions.each do |content, boosters|
        boosters.uniq.each do |booster|
          message.boosts.create!(booster: booster, content: content, created_at: message.created_at, updated_at: message.created_at)
        end
      end
    end

    def helpers
      ApplicationController.helpers
    end
end
