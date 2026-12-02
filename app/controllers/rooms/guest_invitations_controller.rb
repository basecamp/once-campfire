# Turning a closed room's guest invite link on, replacing it, or turning it off.
class Rooms::GuestInvitationsController < ApplicationController
  before_action :ensure_not_guest
  before_action :set_room, :ensure_can_administer

  def create
    @room.reset_guest_join_code
    redirect_to edit_rooms_closed_url(@room)
  end

  def destroy
    @room.disable_guest_invites
    redirect_to edit_rooms_closed_url(@room)
  end

  private
    def set_room
      @room = Current.user.rooms.closeds.find(params[:room_id])
    end

    def ensure_can_administer
      head :forbidden unless Current.user.can_administer?(@room)
    end
end
