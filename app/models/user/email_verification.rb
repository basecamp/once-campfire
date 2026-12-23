module User::EmailVerification
  extend ActiveSupport::Concern

  EMAIL_VERIFICATION_TOKEN_EXPIRES_IN = 1.day

  included do
    validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, on: :email_address_verification
  end

  class_methods do
    def email_verification_token_for(email_address)
      email_verifier.generate(email_address, purpose: :email_verification, expires_in: EMAIL_VERIFICATION_TOKEN_EXPIRES_IN)
    end

    def email_address_verified_by(token)
      email_verifier.verified(token, purpose: :email_verification) if token.present?
    end

    private
      def email_verifier
        Rails.application.message_verifier(:email_verification)
      end
  end

  attr_reader :unverified_email_address

  # A new address is checked like any other, current password and all, but only the link emailed to it makes the
  # change, so nobody can move an account to an address they don't own.
  def update_verifying_email_address(attributes)
    assign_attributes attributes

    if will_save_change_to_email_address? && email_address.present?
      update_and_verify_email_address
    else
      save
    end
  end

  private
    def update_and_verify_email_address
      new_email_address = email_address

      if valid?(:email_address_verification)
        restore_email_address!
        save!

        UsersMailer.email_address_change(self, email_address, new_email_address).deliver_later
        UsersMailer.email_address_change_notice(self, email_address, new_email_address).deliver_later
        @unverified_email_address = new_email_address
      end
    end
end
