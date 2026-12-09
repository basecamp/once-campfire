module User::Notifiable
  extend ActiveSupport::Concern

  included do
    has_many :notifications, dependent: :delete_all

    has_json :settings, email_notifications: true, email_digests: true, time_zone: :string

    generates_token_for :email_unsubscribe

    scope :emailable, -> { active.without_bots.where.not(email_address: nil) }
  end

  def email_notifications?
    Current.account.sends_email_notifications? && settings.email_notifications? && emailable?
  end

  def email_digests?
    Current.account.sends_email_digests? && settings.email_digests? && emailable?
  end

  def deliver_notifications_later
    Notification::DeliverJob.perform_later(self)
  end

  # Claimed by deleting them, so a sweep running in another container can't send the same email
  def deliver_notifications
    pending = notifications.includes(message: :room).order(:created_at).to_a

    if notifications.where(id: pending).delete_all.nonzero? && email_notifications?
      messages = pending.map(&:message).select { it.room_id.in?(visible_room_ids) }
      NotificationsMailer.missed_messages(self, messages).deliver_now if messages.any?
    end
  end

  def time_zone
    ActiveSupport::TimeZone[settings.time_zone.to_s] || Time.zone
  end

  # Once a day, from the digest's hour in the person's time zone
  def digest_due?
    scheduled_at = Time.current.in_time_zone(time_zone).change(hour: EmailDigest::HOUR)
    scheduled_at.past? && (digested_at.nil? || digested_at.before?(scheduled_at))
  end

  def deliver_digest_later
    EmailDigest::DeliverJob.perform_later(self)
  end

  def deliver_digest
    digest = EmailDigest.new(self, since: digested_at || EmailDigest::PERIOD.ago)

    if digest_due? && claim_digest && digest.any? && email_digests?
      NotificationsMailer.digest(digest).deliver_now
    end
  end

  private
    def emailable?
      active? && !bot? && email_address.present?
    end

    def visible_room_ids
      memberships.visible.pluck(:room_id)
    end

    def claim_digest
      self.class.where(id: id, digested_at: digested_at).update_all(digested_at: Time.current) == 1
    end
end
