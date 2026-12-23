class UnsubscribesController < ApplicationController
  SETTINGS = { "notifications" => :email_notifications, "digests" => :email_digests }
  UNSUBSCRIBE_VALUES = { email_notifications: false, email_digests: "never" }

  allow_unauthenticated_access
  # Mail apps unsubscribe with a one-click POST (RFC 8058), which can't carry a CSRF token
  skip_forgery_protection only: :create

  before_action :set_user, :set_setting

  def show
  end

  def create
    @user.update_settings(@setting => UNSUBSCRIBE_VALUES[@setting])
    redirect_to unsubscribe_url(params[:token], from: params[:from])
  end

  private
    def set_user
      unless @user = User.find_by_token_for(:email_unsubscribe, params[:token])
        head :not_found
      end
    end

    def set_setting
      unless @setting = SETTINGS[params[:from]]
        head :not_found
      end
    end
end
