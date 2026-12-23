class EmailNotification::DeliverJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(user)
    user.deliver_email_notifications
  end
end
