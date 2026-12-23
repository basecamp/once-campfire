module User::EmailNotifiable
  extend ActiveSupport::Concern

  included do
    has_many :email_notifications, dependent: :delete_all

    has_json :settings, email_notifications: true, email_digests: EmailDigest::DEFAULT_FREQUENCY, time_zone: :string

    generates_token_for(:email_unsubscribe) { email_address }

    validate :valid_email_digest_frequency

    before_save :schedule_next_digest, if: :digest_schedule_changed?

    scope :emailable, -> { active.without_bots.where.not(email_address: nil) }
    scope :ready_for_email_notifications, -> { where(email_notified_at: nil).or(where(email_notified_at: ..EmailNotification::INTERVAL.ago)) }
    scope :digest_due, -> { where(next_digest_at: ..Time.current) }
  end

  def email_notifications?
    Current.account.sends_email_notifications? && settings.email_notifications? && emailable?
  end

  def email_digest_frequency
    settings.email_digests
  end

  def email_digest_enabled?
    email_digest_frequency != "never"
  end

  def email_digests?
    Current.account.sends_email_digests? && email_digest_enabled? && emailable?
  end

  def subscribed_to_email?(setting)
    case setting
    when :email_notifications then settings.email_notifications?
    when :email_digests then email_digest_enabled?
    else false
    end
  end

  # Settings share one column, so a write from a stale copy would undo another made in the meantime
  def update_settings(changes)
    with_lock { update!(settings: changes) }
  end

  def deliver_email_notifications_later
    EmailNotification::DeliverJob.perform_later(self)
  end

  def deliver_email_notifications
    messages = claim_email_notifications

    if messages.any? && email_notifications?
      NotificationsMailer.missed_messages(self, messages).deliver_now
    end
  end

  def time_zone
    ActiveSupport::TimeZone[settings.time_zone] if settings.time_zone?
  end

  def digest_due?
    next_digest_at.present? && !next_digest_at.future?
  end

  def digest_period
    EmailDigest.period_for(email_digest_frequency)
  end

  def deliver_digest_later
    EmailDigest::DeliverJob.perform_later(self)
  end

  def deliver_digest
    return unless email_digests? && digest_due?

    since = digested_at || digest_period.ago
    if claim_digest
      digest = EmailDigest.new(self, since: since)
      NotificationsMailer.digest(digest).deliver_now if digest.any?
    end
  end

  private
    def emailable?
      active? && !bot? && email_address.present?
    end

    def valid_email_digest_frequency
      unless email_digest_frequency.in?(EmailDigest::FREQUENCIES)
        errors.add(:base, "Email digest frequency is invalid")
      end
    end

    def digest_schedule_changed?
      return true if will_save_change_to_status? || will_save_change_to_role? || will_save_change_to_email_address?
      return false unless will_save_change_to_settings?

      before, after = settings_change_to_be_saved
      before_digest = before&.fetch("email_digests", EmailDigest::DEFAULT_FREQUENCY) || EmailDigest::DEFAULT_FREQUENCY
      after_digest = after&.fetch("email_digests", EmailDigest::DEFAULT_FREQUENCY) || EmailDigest::DEFAULT_FREQUENCY
      before_tz = before&.dig("time_zone")
      after_tz = after&.dig("time_zone")

      before_digest != after_digest || before_tz != after_tz
    end

    def schedule_next_digest
      self.next_digest_at = next_digest_at_from
    end

    def next_digest_at_from(reference = Time.current)
      return nil unless emailable? && email_digest_enabled? && time_zone

      now = reference.in_time_zone(time_zone)

      case email_digest_frequency
      when "daily"
        candidate = now.change(hour: EmailDigest::HOUR)
        candidate > now ? candidate : candidate.tomorrow
      when "weekly"
        candidate = now.beginning_of_week(EmailDigest::WEEKLY_DAY).change(hour: EmailDigest::HOUR)
        candidate > now ? candidate : candidate + 1.week
      end
    end

    # Locked, so a sweep running in another container, or opening a room meanwhile, can't change what's claimed
    def claim_email_notifications
      transaction do
        lock!

        if ready_for_email_notifications? && email_notifications_due?
          messages = take_missed_messages
          update!(email_notified_at: Time.current) if messages.any?
          messages
        else
          []
        end
      end
    end

    def take_missed_messages
      claimed = email_notifications.lock.includes(message: [ :room, :creator, :rich_text_body ]).order(:created_at).to_a
      email_notifications.where(id: claimed).delete_all

      room_ids = memberships.visible.pluck(:room_id)
      claimed.map(&:message).select { it.room_id.in?(room_ids) }
    end

    def ready_for_email_notifications?
      email_notified_at.nil? || email_notified_at.before?(EmailNotification::INTERVAL.ago)
    end

    def email_notifications_due?
      email_notifications.where(created_at: ..EmailNotification::DELAY.ago).exists?
    end

    def claim_digest
      now = Time.current
      self.class.where(id: id, next_digest_at: next_digest_at).update_all(
        digested_at: now,
        next_digest_at: next_digest_at_from(now)
      ) == 1
    end
end
