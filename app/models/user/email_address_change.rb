class User::EmailAddressChange
  EXPIRES_IN = 1.day

  attr_reader :user, :email_address, :previous_email_address

  # The link carries the address it was sent from, so it stops working once the address changes, by this link or
  # any other way.
  def self.find_by_token(token)
    user_id, previous_email_address, email_address = verifier.verified(token, purpose: :email_address_change) if token.present?

    if user = User.active.find_by(id: user_id, email_address: previous_email_address)
      new(user, email_address, previous_email_address)
    end
  end

  # URL-safe, since the token goes in the link's path
  def self.verifier
    @verifier ||= ActiveSupport::MessageVerifier.new(Rails.application.key_generator.generate_key("email_address_change"), url_safe: true)
  end

  def initialize(user, email_address, previous_email_address = user.email_address)
    @user, @email_address, @previous_email_address = user, email_address, previous_email_address
  end

  def token
    self.class.verifier.generate([ user.id, previous_email_address, email_address ], purpose: :email_address_change, expires_in: EXPIRES_IN)
  end

  def apply
    user.update!(email_address: email_address)
  end
end
