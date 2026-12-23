# What happened in someone's unread rooms since their last digest, sent daily or weekly in their time zone
class EmailDigest
  FREQUENCIES = %w[ never daily weekly ].freeze
  DEFAULT_FREQUENCY = "daily"
  HOUR = 8
  WEEKLY_DAY = :monday
  MAX_ROOMS = 10

  attr_reader :user, :since

  class << self
    def deliver_all
      if Current.account.sends_email_digests?
        User.emailable.digest_due.find_each(&:deliver_digest_later)
      end
    end

    def deliver_all_later
      EmailDigest::DeliverAllJob.perform_later
    end

    def period_for(frequency)
      frequency == "weekly" ? 1.week : 1.day
    end
  end

  def initialize(user, since:)
    @user, @since = user, since
  end

  def entries
    @entries ||= all_entries.first(MAX_ROOMS)
  end

  def any?
    all_entries.any?
  end

  def rooms_count
    all_entries.size
  end

  def more_rooms_count
    rooms_count - entries.size
  end

  def messages_count
    all_entries.sum(&:messages_count)
  end

  def weekly?
    user.email_digest_frequency == "weekly"
  end

  private
    def all_entries
      @all_entries ||= unread_memberships.map { Entry.new(it, since, user: user) }.select(&:any?).sort_by(&:position)
    end

    def unread_memberships
      user.memberships.visible.unread.where.not(involvement: :nothing).includes(:room)
    end
end
