class UsersController < ApplicationController
  require_unauthenticated_access only: %i[ new create ]

  before_action :set_user, only: :show
  before_action :verify_join_code, only: %i[ new create ]
  before_action :set_verified_email_address, only: %i[ new create ], if: -> { Current.account.verifies_email_addresses? }

  def new
    @user = User.new(email_address: @verified_email_address)
  end

  def create
    @user = User.create!(user_params)
    start_new_session_for @user
    redirect_to root_url
  rescue ActiveRecord::RecordNotUnique
    redirect_to new_session_url(email_address: user_params[:email_address])
  rescue ActiveRecord::RecordInvalid => error
    redirect_to join_url(params[:join_code], verification_token: params[:verification_token]), alert: error.record.errors.full_messages.to_sentence
  end

  def show
  end

  private
    def set_user
      @user = User.find(params[:id])
    end

    def verify_join_code
      head :not_found if Current.account.join_code != params[:join_code]
    end

    def set_verified_email_address
      unless @verified_email_address = User.email_address_verified_by(params[:verification_token])
        redirect_to join_email_verification_url(params[:join_code]), alert: verification_alert
      end
    end

    def verification_alert
      "That link has expired. Ask for a new one." if params[:verification_token].present?
    end

    def user_params
      if @verified_email_address
        params.require(:user).permit(:name, :avatar, :password).merge(email_address: @verified_email_address)
      else
        params.require(:user).permit(:name, :avatar, :email_address, :password)
      end
    end
end
