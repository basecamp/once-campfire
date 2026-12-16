class UsersMailerPreview < ActionMailer::Preview
  def email_verification
    UsersMailer.email_verification("new@example.com", Account.first.join_code)
  end

  def email_address_change
    UsersMailer.email_address_change(User.without_bots.first, "new@example.com")
  end

  def email_address_change_notice
    UsersMailer.email_address_change_notice(User.without_bots.first, "new@example.com")
  end

  def existing_account
    UsersMailer.existing_account(User.without_bots.first)
  end
end
