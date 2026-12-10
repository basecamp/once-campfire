class NotificationsMailerPreview < ActionMailer::Preview
  def missed_messages
    user = User.without_bots.first
    NotificationsMailer.missed_messages(user, user.reachable_messages.where.not(creator: user).last(4))
  end

  def digest
    user = User.without_bots.first
    NotificationsMailer.digest(EmailDigest.new(user, since: 1.year.ago))
  end
end
