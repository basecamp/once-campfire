class PresenceChannel < RoomChannel
  on_subscribe   :present, unless: :subscription_rejected?
  on_unsubscribe :absent,  unless: :subscription_rejected?

  def present
    membership&.present
    device_present

    broadcast_read_room
  end

  def absent
    membership&.disconnected
    device_absent
  end

  def refresh
    membership&.refresh_connection
    Push::Subscription::Presence.refresh device_push_subscriptions, @room if @device_present
  end

  private
    # A page counts once on its device, however often it says it's present or absent: a hidden page says it's absent,
    # and says so again when it closes.
    def device_present
      Push::Subscription::Presence.present device_push_subscriptions, @room unless @device_present
      @device_present = true
    end

    def device_absent
      Push::Subscription::Presence.absent device_push_subscriptions, @room if @device_present
      @device_present = false
    end

    # The push subscriptions of the browser this page runs in, named by the endpoint the page sent, so that only this
    # device stops being notified about the room while it's open here. Only the user's own subscriptions count.
    def device_push_subscriptions
      if endpoint = params[:push_endpoint].presence
        current_user.push_subscriptions.where(endpoint: endpoint)
      else
        Push::Subscription.none
      end
    end

    # Revoking the membership, deleting the room or deactivating the user closes the connection, and the membership
    # can be gone before that's done. Raising for it when the connection closes would leave its subscriptions in place.
    def membership
      @room.memberships.find_by(user: current_user)
    end

    def broadcast_read_room
      ActionCable.server.broadcast "user_#{current_user.id}_reads", { room_id: @room.id, at: Time.current.to_f }
    end
end
