module User::Bannable
  extend ActiveSupport::Concern

  included do
    # Administrators still see banned users, so they can lift the ban.
    scope :visible_to, ->(user) { user.can_administer? ? where(status: %i[ active banned ]) : active }
  end

  def ban
    transaction do
      create_bans_from_sessions
      apply_ban
      banned!
    end
  end

  def unban
    transaction do
      bans.delete_all
      active!
    end
  end

  def remove_banned_content_later
    RemoveBannedContentJob.perform_later(self)
  end

  def remove_banned_content
    # Up to the last one there is now: the ban may be lifted, and more messages posted, before this is done
    messages.find_each(finish: messages.maximum(:id).to_i) do |message|
      message.destroy
      message.broadcast_remove
    end
  end

  private
    def create_bans_from_sessions
      addresses = sessions.pluck(:ip_address).compact_blank.uniq

      addresses.select { Ban.public_address?(it) }.each do |ip|
        bans.create!(ip_address: ip)
      end
    end

    def apply_ban
      close_remote_connections
      sessions.delete_all
      remove_banned_content_later
    end
end
