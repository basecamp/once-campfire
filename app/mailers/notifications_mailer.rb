class NotificationsMailer < ApplicationMailer
  EXCERPT_LENGTH = 200

  helper RoomsHelper, Users::AvatarsHelper

  after_action :set_unsubscribe_headers

  def missed_messages(user, messages)
    @user = user
    @messages_by_room = messages.group_by(&:room)
    @unsubscribe_url = email_unsubscribe_url(user.generate_token_for(:email_unsubscribe), from: :missed_messages)

    mail to: user.email_address, subject: missed_messages_subject(messages)
  end

  def digest(digest)
    @user, @digest = digest.user, digest
    @unsubscribe_url = email_unsubscribe_url(@user.generate_token_for(:email_unsubscribe), from: :digests)

    mail to: @user.email_address, subject: "#{pluralize(digest.messages_count, "new message")} in #{Current.account.name}"
  end

  private
    helper_method def message_excerpt(message)
      message.plain_text_body.squish.truncate(EXCERPT_LENGTH, omission: "…")
    end

    # Mail apps show their own unsubscribe button for these, and press it with a one-click POST
    def set_unsubscribe_headers
      headers["List-Unsubscribe"] = "<#{@unsubscribe_url}>"
      headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
    end

    def missed_messages_subject(messages)
      room = messages.first.room

      if @messages_by_room.many?
        "#{pluralize(messages.size, "new message")} in #{@messages_by_room.size} conversations"
      elsif room.direct?
        "#{messages.map(&:creator).uniq.map(&:name).to_sentence} sent you #{pluralize(messages.size, "message")}"
      else
        "#{pluralize(messages.size, "new message")} in #{room.name}"
      end
    end

    def pluralize(count, noun)
      "#{count} #{noun.pluralize(count)}"
    end
end
