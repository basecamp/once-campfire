class UsersMailerPreview < ActionMailer::Preview
  def email_verification
    UsersMailer.email_verification("new@example.com", Account.first.join_code)
  end

  def existing_account
    UsersMailer.existing_account(User.without_bots.first)
  end
end
