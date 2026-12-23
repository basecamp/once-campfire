class EmailUnsubscribesController < ApplicationController
  EMAIL_SETTINGS = { "missed_messages" => :email_notifications, "digests" => :email_digests }
  UNSUBSCRIBE_VALUES = { email_notifications: false, email_digests: "never" }

  allow_unauthenticated_access
  # Mail apps unsubscribe with a server-to-server one-click POST (RFC 8058) that carries no browser fetch headers
  protect_from_forgery using: :header_only, with: :exception, unless: :one_click_unsubscribe?

  before_action :set_user, :set_email_setting

  def show
  end

  def create
    @user.update_settings(@email_setting => UNSUBSCRIBE_VALUES[@email_setting])
    redirect_to email_unsubscribe_url(params[:token], from: params[:from])
  end

  private
    def one_click_unsubscribe?
      action_name == "create" && params["List-Unsubscribe"] == "One-Click"
    end

    def set_user
      unless @user = User.find_by_token_for(:email_unsubscribe, params[:token])
        head :not_found
      end
    end

    def set_email_setting
      unless @email_setting = EMAIL_SETTINGS[params[:from]]
        head :not_found
      end
    end
end
