# Signing up through a room's guest invite link.
class GuestsController < ApplicationController
  require_unauthenticated_access
  before_action :set_room

  def new
    @user = User.new
  end

  def create
    guest = @room.admit_guest(user_params)
    start_new_session_for guest
    redirect_to room_url(@room)
  rescue ActiveRecord::RecordNotUnique
    redirect_to new_session_url(email_address: user_params[:email_address])
  end

  private
    def set_room
      @room = Rooms::Closed.find_by(guest_join_code: params[:guest_join_code].presence)
      head :not_found unless @room
    end

    def user_params
      params.require(:user).permit(:name, :avatar, :email_address, :password)
    end
end
