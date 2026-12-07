class UsersMailer < ApplicationMailer
  def email_verification(email_address, join_code)
    @join_url = join_url(join_code, verification: User.email_verification_token_for(email_address))

    mail to: email_address, subject: "Finish joining #{Current.account.name} on Campfire"
  end
end
