# A message someone would have been pushed about, waiting to go out by email. Each person's wait starts with their
# oldest one, so a burst of messages arrives together, and emails go out at most once an interval. Opening the room
# clears its notifications.
class EmailNotification < ApplicationRecord
  DELAY = 15.minutes
  INTERVAL = 2.hours

  belongs_to :user
  belongs_to :room
  belongs_to :message

  class << self
    def create_for_later(message)
      EmailNotification::CreateJob.perform_later(message) if Current.account.sends_email_notifications?
    end

    def create_for(message)
      if Current.account.sends_email_notifications?
        transaction do
          recipients = recipients_of(message)
          insert_all recipients.map { { user_id: it.id, room_id: message.room_id, message_id: message.id, created_at: Time.current } } if recipients.any?
        end
      end
    end

    def deliver_all
      User.where(id: due.select(:user_id)).ready_for_email_notifications.find_each(&:deliver_email_notifications_later)
    end

    def deliver_all_later
      EmailNotification::DeliverAllJob.perform_later
    end

    private
      # The same people a push goes to, members away from the room and involved in everything or mentioned, unless
      # they read it before this ran
      def recipients_of(message)
        memberships = message.room.memberships.visible.disconnected.unread.where.not(user_id: message.creator_id)
        involved = memberships.involved_in_everything.or(memberships.involved_in_mentions.where(user_id: message.mentionees.select(:id)))

        User.emailable.where(id: involved.select(:user_id)).select(&:email_notifications?)
      end

      def due
        group(:user_id).having("MIN(created_at) <= ?", DELAY.ago)
      end
  end
end
