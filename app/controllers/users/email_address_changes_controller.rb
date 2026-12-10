class Users::EmailAddressChangesController < ApplicationController
  before_action :set_email_address_change

  def show
  end

  def update
    @email_address_change.apply
    redirect_to user_profile_url, notice: "✓"
  rescue ActiveRecord::RecordNotUnique
    redirect_to user_profile_url, alert: "Someone else already uses #{@email_address_change.email_address}."
  end

  private
    def set_email_address_change
      @email_address_change = User::EmailAddressChange.find_by_token(params[:token])

      if @email_address_change&.user != Current.user
        redirect_to user_profile_url, alert: "That link has expired. Change your email address again for a new one."
      end
    end
end
