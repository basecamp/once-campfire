# What happened in someone's unread rooms since their last digest, sent each morning in their time zone
class EmailDigest
  PERIOD = 1.day
  HOUR = 8

  attr_reader :user, :since

  class << self
    def deliver_all
      if Current.account.sends_email_digests?
        User.emailable.find_each do |user|
          user.deliver_digest_later if user.email_digests? && user.digest_due?
        end
      end
    end

    def deliver_all_later
      EmailDigest::DeliverAllJob.perform_later
    end
  end

  def initialize(user, since:)
    @user, @since = user, since
  end

  def entries
    @entries ||= unread_memberships.map { Entry.new(it, since) }.select(&:any?).sort_by(&:position)
  end

  def any?
    entries.any?
  end

  def messages_count
    entries.sum(&:messages_count)
  end

  private
    def unread_memberships
      user.memberships.visible.unread.where.not(involvement: :nothing).includes(:room)
    end
end
