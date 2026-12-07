module User::EmailVerification
  extend ActiveSupport::Concern

  EMAIL_VERIFICATION_TOKEN_EXPIRES_IN = 1.day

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
end
