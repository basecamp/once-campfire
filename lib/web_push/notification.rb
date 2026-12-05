class WebPush::Notification
  def initialize(title:, body:, path:, badge:, endpoint:, endpoint_ip_resolver:, p256dh_key:, auth_key:, room_id: nil, at: nil)
    @title, @body, @path, @badge, @room_id, @at = title, body, path, badge, room_id, at
    @endpoint, @endpoint_ip_resolver, @p256dh_key, @auth_key = endpoint, endpoint_ip_resolver, p256dh_key, auth_key
  end

  def deliver(connection: nil)
    if endpoint_ip = @endpoint_ip_resolver.call
      WebPush.payload_send \
        message: encoded_message,
        endpoint: @endpoint, endpoint_ip: endpoint_ip, p256dh: @p256dh_key, auth: @auth_key,
        vapid: vapid_identification,
        connection: connection,
        urgency: "high"
    end
  end

  private
    def vapid_identification
      { subject: "mailto:support@37signals.com" }.merge \
        Rails.configuration.x.vapid.symbolize_keys
    end

    # A page finds a room's notifications by its id, to close them once the room is read, but not the ones for messages
    # posted after the read.
    def encoded_message
      JSON.generate title: @title, options: { body: @body, icon: icon_path, data: { path: @path, badge: @badge, room_id: @room_id, at: @at } }
    end

    def icon_path
      Rails.application.routes.url_helpers.account_logo_path
    end
end
