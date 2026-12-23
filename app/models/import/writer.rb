# Writes each message once, back-dated and without the notifications a new message sends
class Import::Writer
  Upload = Data.define(:name, :fetch, :url) do
    # The url is of a file kept elsewhere, to link to
    def initialize(name:, fetch: -> { }, url: nil) = super
  end

  def initialize(room, import:)
    @room, @import = room, import
  end

  # Campfire has no threads, so a reply starts with a quote of the message it answers, as replying in Campfire does
  def write(key:, creator:, created_at:, html:, reply_to: nil, files: [], reactions: {})
    @import.progressed

    if Import::Origin.record_for(key).nil? && (html.present? || files.any?)
      attachments = download(files)
      body = [ quote(reply_to), html ].join

      begin
        messages = []
        Import::Origin.find_or_create(key) do
          messages = write_messages(creator, created_at, body, attachments)
          boost messages.first, reactions
          messages.first
        end

        messages.select(&:attachment?).each(&:process_attachment)
      ensure
        attachments.each { |_, io| io&.close }
      end
    end
  end

  private
    def download(files)
      files.map do |file|
        [ file, file.fetch.call ].tap { @import.progressed }
      end
    end

    def quote(key)
      if key && (message = Import::Origin.record_for(key))
        render "accounts/imports/quote", message: message
      end
    end

    def write_messages(creator, created_at, body, attachments)
      messages = []

      if body.present?
        messages << create(creator: creator, created_at: created_at, body: body)
      end

      attachments.each.with_index(1) do |(file, io), offset|
        messages << attach(file, io, creator: creator, created_at: created_at + Rational(offset, 1000))
      end

      messages
    end

    # Not through @room.messages, which would keep every message written to the room in memory until the room is done
    def create(**attributes)
      Message.create!(**attributes, room: @room, updated_at: attributes[:created_at], imported: true)
    end

    def attach(file, io, **attributes)
      if io && Message.attachment_size_allowed?(io.size)
        create(**attributes, attachment: { io: io, filename: file.name })
      elsif file.url
        create(**attributes, body: render("accounts/imports/outside_file", name: file.name, url: file.url))
      else
        create(**attributes, body: render("accounts/imports/missing_file", name: file.name))
      end
    end

    def boost(message, reactions)
      reactions.each do |content, boosters|
        boosters.uniq.each do |booster|
          message.boosts.create!(booster: booster, content: content, created_at: message.created_at, updated_at: message.created_at)
        end
      end
    end

    def render(partial, **locals)
      ApplicationController.render(partial: partial, locals: locals)
    end
end
