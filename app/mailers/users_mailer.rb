class UsersMailer < ApplicationMailer
  def email_verification(email_address, join_code)
    @join_url = join_url(join_code, verification_token: User.email_verification_token_for(email_address))

    mail to: email_address, subject: "Finish joining #{Current.account.name}"
  end

  # Takes the previous address rather than reading it when the job runs, so a change made in the meantime can't
  # revive this link or send the notice to the new address.
  def email_address_change(user, previous_email_address, email_address)
    @user = user
    @email_address_change_url = user_email_address_change_url(User::EmailAddressChange.new(user, email_address, previous_email_address).token)

    mail to: email_address, subject: "Confirm your new email address for #{Current.account.name}"
  end

  def email_address_change_notice(user, previous_email_address, email_address)
    @user = user
    @email_address = email_address

    mail to: previous_email_address, subject: "Someone asked to change your email address on #{Current.account.name}"
  end

  def existing_account(user)
    @user = user

    mail to: user.email_address, subject: "You already have an account on #{Current.account.name}"
  end
end
