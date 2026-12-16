class UsersMailerPreview < ActionMailer::Preview
  def email_verification
    UsersMailer.email_verification("new@example.com", Account.first.join_code)
  end

  def email_address_change
    user = User.without_bots.first
    UsersMailer.email_address_change(user, user.email_address, "new@example.com")
  end

  def email_address_change_notice
    user = User.without_bots.first
    UsersMailer.email_address_change_notice(user, user.email_address, "new@example.com")
  end

  def existing_account
    UsersMailer.existing_account(User.without_bots.first)
  end
end
