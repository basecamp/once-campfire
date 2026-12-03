class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    @reset_token = user.password_reset_token

    mail to: user.email_address, subject: "Reset your Campfire password"
  end
end
