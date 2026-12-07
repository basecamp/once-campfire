class Users::EmailVerificationsController < ApplicationController
  require_unauthenticated_access

  before_action :verify_join_code, :ensure_email_addresses_are_verified
  before_action :ensure_email_address_is_valid, only: :create

  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { reject_too_many_requests }
  # Also by address, so nobody can flood one person's inbox from many IPs
  rate_limit to: 3, within: 15.minutes, only: :create, by: -> { email_address },
    name: "address", with: -> { reject_too_many_requests }

  def new
  end

  def create
    if user = User.active.without_bots.find_by("lower(email_address) = ?", email_address)
      UsersMailer.existing_account(user).deliver_later
    else
      UsersMailer.email_verification(email_address, params[:join_code]).deliver_later
    end

    redirect_to join_email_verification_url(params[:join_code]), notice: "Check your email for a link to finish signing up."
  end

  private
    def verify_join_code
      head :not_found if Current.account.join_code != params[:join_code]
    end

    def ensure_email_addresses_are_verified
      redirect_to join_url(params[:join_code]) unless Current.account.verifies_email_addresses?
    end

    # One plain address, so a list or a display name can't reach other inboxes or get its own rate limit
    def ensure_email_address_is_valid
      unless email_address.match?(URI::MailTo::EMAIL_REGEXP)
        redirect_to join_email_verification_url(params[:join_code]), alert: "Enter an email address like name@example.com."
      end
    end

    def email_address
      params.expect(:email_address).strip.downcase
    end

    def reject_too_many_requests
      redirect_to join_email_verification_url(params[:join_code]), alert: "Too many requests. Try again in a few minutes."
    end
end
