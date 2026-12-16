class Notification::DeliverJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(user)
    user.deliver_notifications
  end
end
