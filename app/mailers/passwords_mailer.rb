class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    @reset_token = user.password_reset_token

    mail to: user.email_address, subject: "Here's your link to a new password for #{Current.account.name}"
  end
end
