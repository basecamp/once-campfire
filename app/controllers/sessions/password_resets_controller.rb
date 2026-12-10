class Sessions::PasswordResetsController < ApplicationController
  allow_unauthenticated_access
  before_action :ensure_email_is_enabled

  rate_limit to: 10, within: 3.minutes, only: %i[ create update ], with: -> { reject_too_many_requests }
  # Also by address, so nobody can flood one person's inbox from many IPs
  rate_limit to: 3, within: 15.minutes, only: :create, by: -> { params[:email_address].to_s.downcase },
    name: "address", with: -> { reject_too_many_requests }

  before_action :ensure_user_exists, only: :new
  before_action :set_user, only: :show

  def new
  end

  def create
    if user = User.active.without_bots.find_by(email_address: params.expect(:email_address))
      PasswordsMailer.reset(user).deliver_later
    end

    redirect_to new_session_password_reset_url, notice: "Check your email for a link to choose a new password."
  end

  def show
  end

  def update
    if user = User.reset_password(params[:token], params.expect(:password))
      start_new_session_for user
      redirect_to post_authenticating_url
    else
      ask_for_a_new_link
    end
  rescue ActiveRecord::RecordInvalid
    # The password changed again, or the user was banned or deactivated, before this browser's new session could start.
    redirect_to new_session_url
  end

  private
    def ensure_email_is_enabled
      head :not_found unless PasswordsMailer.perform_deliveries
    end

    def reject_too_many_requests
      redirect_to new_session_password_reset_url, alert: "Too many requests. Try again in a few minutes."
    end

    def ensure_user_exists
      redirect_to first_run_url if User.none?
    end

    def set_user
      unless @user = User.active.find_by_password_reset_token(params[:token])
        ask_for_a_new_link
      end
    end

    def ask_for_a_new_link
      redirect_to new_session_password_reset_url, alert: "That link has expired. Ask for a new one."
    end
end
