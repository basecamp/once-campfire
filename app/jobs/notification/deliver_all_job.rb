class Notification::DeliverAllJob < ApplicationJob
  def perform
    Notification.deliver_all
  end
end
