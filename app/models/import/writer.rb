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

    if Import::Origin.record_for(key)
      copy_missing files, creator: creator, created_at: created_at
    elsif html.present? || files.any?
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
      files.map { [ it, fetch(it) ] }
    end

    def fetch(file)
      file.fetch.call.tap { @import.progressed }
    end

    # Links in an export expire, so a file that couldn't be copied can come with a newer one, in place of the line saying so
    def copy_missing(files, creator:, created_at:)
      files.each.with_index(1) do |file, offset|
        sent_then = @room.messages.where(creator: creator, created_at: file_time(created_at, offset))

        if message = sent_then.find { missing?(it, file) }
          copy file, message
        end
      end
    end

    def missing?(message, file)
      !message.attachment? && message.body&.body == missing_line(file)
    end

    def copy(file, message)
      io = fetch(file)

      if copied?(io) && replace_with_file(message, file, io)
        message.process_attachment
      end
    ensure
      io&.close
    end

    # Someone can edit or delete the line while the file is downloaded, which can take minutes
    def replace_with_file(message, file, io)
      message.with_lock do
        if missing?(message, file)
          message.update! body: nil, attachment: { io: io, filename: file.name }, updated_at: Time.current
        end
      end
    rescue ActiveRecord::RecordNotFound
      false
    end

    def copied?(io)
      io && Message.attachment_size_allowed?(io.size)
    end

    # Files follow their message's text, in order
    def file_time(created_at, offset)
      created_at + Rational(offset, 1000)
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
        messages << attach(file, io, creator: creator, created_at: file_time(created_at, offset))
      end

      messages
    end

    # Not through @room.messages, which would keep every message written to the room in memory until the room is done
    def create(**attributes)
      Message.create!(**attributes, room: @room, updated_at: attributes[:created_at], imported: true)
    end

    def attach(file, io, **attributes)
      if copied?(io)
        create(**attributes, attachment: { io: io, filename: file.name })
      elsif file.url
        create(**attributes, body: render("accounts/imports/outside_file", name: file.name, url: file.url))
      else
        create(**attributes, body: missing_line(file))
      end
    end

    def missing_line(file)
      ActionText::Content.new(render("accounts/imports/missing_file", name: file.name))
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
