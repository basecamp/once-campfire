class Rooms::DirectsController < RoomsController
  before_action :set_room, only: %i[ edit destroy ]
  def new
    @room = Rooms::Direct.new
  end

  def create
    room = Rooms::Direct.find_or_create_for(selected_users)

    broadcast_create_room(room)
    redirect_to room_url(room)
  end

  def edit
  end

  private
    def selected_users
      User.where(id: Current.user.reachable_users.where(id: selected_users_ids).ids.including(Current.user.id))
    end

    def selected_users_ids
      params.fetch(:user_ids, [])
    end

    def broadcast_create_room(room)
      room.memberships.each do |membership|
        membership.broadcast_prepend_to membership.user, :rooms, target: :direct_rooms, partial: "users/sidebars/rooms/direct"
      end
    end

    # All users in a direct room can administer it. Only direct rooms, though: this
    # relaxation is why room_scope below has to keep every other type out of reach.
    def ensure_can_administer
      true
    end

    def room_scope
      Current.user.rooms.directs
    end
end
