class UsersMailer < ApplicationMailer
  def email_verification(email_address, join_code)
    @join_url = join_url(join_code, verification: User.email_verification_token_for(email_address))

    mail to: email_address, subject: "You're almost in! Finish joining #{Current.account.name}"
  end

  def existing_account(user)
    @user = user

    mail to: user.email_address, subject: "Good news, you're already on #{Current.account.name}"
  end
end
