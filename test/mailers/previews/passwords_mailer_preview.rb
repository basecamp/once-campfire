class PasswordsMailerPreview < ActionMailer::Preview
  def reset
    PasswordsMailer.reset(User.without_bots.first)
  end
end
