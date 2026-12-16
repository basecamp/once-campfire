module ApplicationCable
  class Connection < ActionCable::Connection::Base
    include Authentication::SessionLookup

    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private
      def find_verified_user
        if @verified_session = find_session_by_cookie
          @verified_session.user
        else
          reject_unauthorized_connection
        end
      end

      # Signing out, changing the password, a ban or a deactivation ends sessions and disconnects their
      # connections via the internal channel, but a connection that authenticated just before subscribing
      # could miss that broadcast. Re-verify the session once the internal disconnect channel is subscribed
      # so revoked sessions close immediately without polling on every heartbeat.
      def subscribe_to_internal_channel
        super
        close_unless_session_remains
      end

      def close_unless_session_remains
        return unless @verified_session

        unless Session.joins(:user).merge(User.active).exists?(@verified_session.id)
          close reason: ActionCable::INTERNAL[:disconnect_reasons][:unauthorized]
        end
      ensure
        @verified_session = nil
      end
  end
end
