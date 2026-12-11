# A device with a room open. New messages in that room don't push to the device while it's there, but they still push
# to the member's other devices, so a phone buzzes about a room that's open on the laptop and the laptop stays quiet.
#
# A page names its device by its push subscription's endpoint when it joins the room's PresenceChannel. Like a
# membership, a presence counts the pages showing the room, so that closing one of two tabs, or a page that leaves
# the room as it opens it again, doesn't leave the device notified about a room it shows. A device that stops
# refreshing without saying it left, like a phone that suspended the app, counts as gone after the same TTL.
class Push::Subscription::Presence < ApplicationRecord
  belongs_to :push_subscription, class_name: "Push::Subscription"
  belongs_to :room

  scope :current, -> { where(connected_at: Membership::Connectable::CONNECTION_TTL.ago..) }

  class << self
    # One more page shows the room. A presence that lapsed starts counting again.
    def present(subscriptions, room)
      upsert subscriptions, room, connections: "CASE WHEN connected_at >= :fresh THEN connections + 1 ELSE 1 END"
    end

    # A page says it still shows the room.
    def refresh(subscriptions, room)
      upsert subscriptions, room, connections: "CASE WHEN connected_at >= :fresh THEN connections ELSE 1 END"
    end

    # One page fewer shows the room, and once none does, the device is notified about it again.
    def absent(subscriptions, room)
      transaction do
        presences = where(push_subscription: subscriptions, room: room)
        presences.update_all "connections = connections - 1"
        presences.where(connections: ..0).delete_all
      end
    end

    private
      def upsert(subscriptions, room, connections:)
        now = Time.current
        rows = Push::Subscription.where(id: subscriptions).ids.map do |id|
          { push_subscription_id: id, room_id: room.id, connections: 1, connected_at: now, created_at: now, updated_at: now }
        end

        if rows.any?
          update = sanitize_sql_array [ "connections = #{connections}, connected_at = excluded.connected_at, updated_at = excluded.updated_at",
            fresh: Membership::Connectable::CONNECTION_TTL.ago ]

          upsert_all rows, unique_by: %i[ push_subscription_id room_id ], on_duplicate: Arel.sql(update), record_timestamps: false
        end
      rescue ActiveRecord::InvalidForeignKey
        # The subscription or the room went in the meantime, and with it what there was to mark
      end
  end
end
